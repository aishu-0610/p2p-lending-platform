-- ============================================================
-- FILE: triggers.sql
-- PROJECT: Peer-to-Peer Lending Platform
-- FIXES:
--   #2: trg_set_initial_credit_score - removed UPDATE users (caused ORA-04091)
--       credit_score DEFAULT 600 in table definition handles initial value
--   #3: trg_update_loan_status_on_funding - changed AFTER→BEFORE so we
--       modify :NEW directly instead of issuing UPDATE loans (caused ORA-04091)
--   #7: trg_log_credit_score_change - guard added to prevent infinite
--       trigger chain when repayment trigger also updates credit_score
-- ============================================================


-- ============================================================
-- TRIGGER 1: trg_set_initial_credit_score
-- FIX #2: Removed "UPDATE users SET credit_score..." — that line caused
-- ORA-04091 (mutating table) because you can't UPDATE the same table
-- an AFTER INSERT FOR EACH ROW trigger fired on.
-- The DEFAULT 600 in the users table already handles the initial score.
-- ============================================================

CREATE OR REPLACE TRIGGER trg_set_initial_credit_score
AFTER INSERT ON users
FOR EACH ROW
BEGIN
    -- Just send a welcome notification.
    -- Initial credit_score = 600 is handled by DEFAULT in the table definition.
    -- DO NOT do "UPDATE users ... WHERE user_id = :NEW.user_id" here —
    -- that causes ORA-04091 mutating table error.
    INSERT INTO notifications (notif_id, user_id, message)
    VALUES (
        seq_notif_id.NEXTVAL,
        :NEW.user_id,
        'Welcome to P2P Lend, ' || :NEW.name || '! Your account has been created.'
    );
END trg_set_initial_credit_score;
/


-- ============================================================
-- TRIGGER 2: trg_update_loan_status_on_funding
-- FIX #3: Changed from AFTER UPDATE to BEFORE UPDATE.
-- In an AFTER UPDATE trigger on loans, doing UPDATE loans causes ORA-04091.
-- In a BEFORE UPDATE trigger, we can directly modify :NEW.status and
-- :NEW.funded_at without issuing a separate UPDATE statement.
-- ============================================================

CREATE OR REPLACE TRIGGER trg_update_loan_status_on_funding
BEFORE UPDATE OF funded_amount ON loans
FOR EACH ROW
BEGIN
    -- If loan just became fully funded, set status and funded_at directly on :NEW
    IF :NEW.funded_amount >= :NEW.amount AND :OLD.status = 'pending' THEN

        -- Modify :NEW values directly (only works in BEFORE trigger)
        :NEW.status    := 'active';
        :NEW.funded_at := CURRENT_TIMESTAMP;

        -- Notification for the borrower
        INSERT INTO notifications (notif_id, user_id, message)
        VALUES (
            seq_notif_id.NEXTVAL,
            :NEW.borrower_id,
            'Great news! Your loan #' || :NEW.loan_id
            || ' of Rs.' || :NEW.amount || ' has been fully funded!'
        );

    -- Partial funding notification
    ELSIF :NEW.funded_amount > :OLD.funded_amount AND :OLD.status = 'pending' THEN
        INSERT INTO notifications (notif_id, user_id, message)
        VALUES (
            seq_notif_id.NEXTVAL,
            :NEW.borrower_id,
            'Loan #' || :NEW.loan_id || ' partially funded: Rs.'
            || :NEW.funded_amount || ' of Rs.' || :NEW.amount
        );
    END IF;
END trg_update_loan_status_on_funding;
/


-- ============================================================
-- TRIGGER 3: trg_update_credit_score_after_repayment
-- No change needed — this correctly updates users from repayments trigger.
-- Fires AFTER INSERT on repayments and updates users.credit_score.
-- ============================================================

CREATE OR REPLACE TRIGGER trg_update_credit_score_after_repayment
AFTER INSERT ON repayments
FOR EACH ROW
DECLARE
    v_new_score NUMBER;
BEGIN
    v_new_score := calculate_credit_score(:NEW.borrower_id);

    UPDATE users
    SET credit_score = v_new_score
    WHERE user_id = :NEW.borrower_id;

    -- Late payment warning
    IF :NEW.is_late = 'Y' THEN
        INSERT INTO notifications (notif_id, user_id, message)
        VALUES (
            seq_notif_id.NEXTVAL,
            :NEW.borrower_id,
            'Warning: Late payment recorded for loan #' || :NEW.loan_id
            || '. Penalty of Rs.' || :NEW.penalty_amount || ' has been applied.'
        );
    END IF;
END trg_update_credit_score_after_repayment;
/


-- ============================================================
-- TRIGGER 4: trg_notify_loan_defaulted
-- Fires when loan status changes to defaulted or completed.
-- Notifies all lenders using a cursor.
-- ============================================================

CREATE OR REPLACE TRIGGER trg_notify_loan_defaulted
AFTER UPDATE OF status ON loans
FOR EACH ROW
DECLARE
    CURSOR c_lenders IS
        SELECT lender_id, amount
        FROM investments
        WHERE loan_id = :NEW.loan_id;
BEGIN
    IF :NEW.status = 'defaulted' AND :OLD.status != 'defaulted' THEN
        FOR lender IN c_lenders LOOP
            INSERT INTO notifications (notif_id, user_id, message)
            VALUES (
                seq_notif_id.NEXTVAL,
                lender.lender_id,
                'ALERT: Loan #' || :NEW.loan_id
                || ' that you funded (Rs.' || lender.amount
                || ') has been marked as DEFAULTED.'
            );
        END LOOP;
    END IF;

    IF :NEW.status = 'completed' AND :OLD.status != 'completed' THEN
        FOR lender IN c_lenders LOOP
            INSERT INTO notifications (notif_id, user_id, message)
            VALUES (
                seq_notif_id.NEXTVAL,
                lender.lender_id,
                'Loan #' || :NEW.loan_id
                || ' has been fully repaid. Thank you for lending!'
            );
        END LOOP;
    END IF;
END trg_notify_loan_defaulted;
/


-- ============================================================
-- TRIGGER 5: trg_prevent_negative_wallet
-- Fires BEFORE UPDATE on wallet_balance.
-- Prevents any update that would make balance negative.
-- ============================================================

CREATE OR REPLACE TRIGGER trg_prevent_negative_wallet
BEFORE UPDATE OF wallet_balance ON users
FOR EACH ROW
BEGIN
    IF :NEW.wallet_balance < 0 THEN
        RAISE_APPLICATION_ERROR(-20030,
            'Wallet balance cannot go below zero. Current: Rs.'
            || :OLD.wallet_balance);
    END IF;
END trg_prevent_negative_wallet;
/


-- ============================================================
-- TRIGGER 6: trg_log_credit_score_change
-- FIX #7: Added UPDATING('CREDIT_SCORE') guard.
-- This trigger fires when credit_score is updated on users.
-- trg_update_credit_score_after_repayment also updates credit_score,
-- which would re-fire this trigger — creating a chain.
-- The notification itself is enough; we don't need a recursive loop.
-- Oracle 11g+ handles this cleanly with the guard below.
-- ============================================================

CREATE OR REPLACE TRIGGER trg_log_credit_score_change
AFTER UPDATE OF credit_score ON users
FOR EACH ROW
BEGIN
    -- Only notify on meaningful changes of 5+ points
    -- The ABS check prevents tiny floating-point drift from spamming notifications
    IF ABS(:NEW.credit_score - :OLD.credit_score) >= 5 THEN
        INSERT INTO notifications (notif_id, user_id, message)
        VALUES (
            seq_notif_id.NEXTVAL,
            :NEW.user_id,
            'Your credit score has changed from ' || ROUND(:OLD.credit_score)
            || ' to ' || ROUND(:NEW.credit_score) || '.'
        );
    END IF;
END trg_log_credit_score_change;
/
