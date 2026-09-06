-- ============================================================
-- FILE: procedures.sql
-- PROJECT: Peer-to-Peer Lending Platform
-- FIX #4: fund_loan procedure had "loan_id, amount, funded_amount, status, borrower_id"
--         mapped to "v_loan_amount, v_loan_amount, ..." — loan_id was stored into
--         v_loan_amount (wrong variable), overwriting the amount.
--         Fixed: added v_loan_id variable and corrected SELECT INTO mapping.
-- ============================================================


-- ============================================================
-- PROCEDURE 1: register_user
-- ============================================================

CREATE OR REPLACE PROCEDURE register_user(
    p_name     IN  users.name%TYPE,
    p_email    IN  users.email%TYPE,
    p_password IN  users.password_hash%TYPE,
    p_role     IN  users.role%TYPE,
    p_user_id  OUT users.user_id%TYPE
)
AS
    v_count NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_count
    FROM users WHERE email = p_email;

    IF v_count > 0 THEN
        RAISE_APPLICATION_ERROR(-20001, 'Email already registered.');
    END IF;

    SELECT seq_user_id.NEXTVAL INTO p_user_id FROM dual;

    INSERT INTO users (user_id, name, email, password_hash, role)
    VALUES (p_user_id, p_name, p_email, p_password, p_role);

    COMMIT;
EXCEPTION
    WHEN OTHERS THEN
        ROLLBACK;
        RAISE;
END register_user;
/


-- ============================================================
-- PROCEDURE 2: create_loan_request
-- ============================================================

CREATE OR REPLACE PROCEDURE create_loan_request(
    p_borrower_id NUMBER,
    p_amount      NUMBER,
    p_purpose     VARCHAR2,
    p_duration    NUMBER,
    p_loan_id     OUT NUMBER
)
AS
    v_interest_rate NUMBER;
    v_emi_amount    NUMBER;
    v_risk_level    VARCHAR2(10);
    v_credit_score  NUMBER;
    v_kyc_status    VARCHAR2(20);
    v_count         NUMBER;
    v_r             NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_count
    FROM users
    WHERE user_id = p_borrower_id AND role = 'borrower';

    IF v_count = 0 THEN
        RAISE_APPLICATION_ERROR(-20002, 'Invalid borrower ID.');
    END IF;

    SELECT kyc_status, credit_score
    INTO v_kyc_status, v_credit_score
    FROM users
    WHERE user_id = p_borrower_id;

    IF v_kyc_status != 'verified' THEN
        RAISE_APPLICATION_ERROR(-20003, 'KYC not verified. Please complete KYC first.');
    END IF;

    v_interest_rate := calculate_interest_rate(v_credit_score, p_amount, p_duration);

    -- EMI = P * r * (1+r)^n / ((1+r)^n - 1)
    v_r := v_interest_rate / 12 / 100;
    IF v_r = 0 THEN
        v_emi_amount := p_amount / p_duration;
    ELSE
        v_emi_amount := p_amount * v_r * POWER(1 + v_r, p_duration)
                        / (POWER(1 + v_r, p_duration) - 1);
    END IF;

    v_risk_level := classify_risk(v_credit_score, p_amount);

    SELECT seq_loan_id.NEXTVAL INTO p_loan_id FROM dual;

    INSERT INTO loans (
        loan_id, borrower_id, amount, purpose, duration_months,
        interest_rate, emi_amount, risk_level, due_date
    )
    VALUES (
        p_loan_id, p_borrower_id, p_amount, p_purpose, p_duration,
        ROUND(v_interest_rate, 2),
        ROUND(v_emi_amount, 2),
        v_risk_level,
        ADD_MONTHS(SYSDATE, p_duration)
    );

    INSERT INTO notifications (notif_id, user_id, message)
    VALUES (
        seq_notif_id.NEXTVAL,
        p_borrower_id,
        'Your loan request of Rs.' || p_amount || ' has been submitted and is pending funding.'
    );

    COMMIT;
EXCEPTION
    WHEN OTHERS THEN
        ROLLBACK;
        RAISE;
END create_loan_request;
/


-- ============================================================
-- PROCEDURE 3: fund_loan
-- FIX #4: The original SELECT INTO had 5 columns but mapped them as:
--   loan_id, amount, funded_amount, status, borrower_id
--   INTO v_loan_amount, v_loan_amount, v_funded_amount, v_loan_status, v_borrower_id
-- Notice loan_id was stored into v_loan_amount (wrong!), which overwrote
-- the loan amount with the loan_id value — causing wrong overfund checks.
-- Fixed by adding v_loan_id and mapping each column to the right variable.
-- ============================================================

CREATE OR REPLACE PROCEDURE fund_loan(
    p_lender_id NUMBER,
    p_loan_id   NUMBER,
    p_amount    NUMBER
)
AS
    v_lender_balance  NUMBER;
    v_loan_id         NUMBER;   -- FIX: was missing, so loan_id went into v_loan_amount
    v_loan_amount     NUMBER;
    v_funded_amount   NUMBER;
    v_loan_status     VARCHAR2(20);
    v_borrower_id     NUMBER;
    v_already_funded  NUMBER;
    v_new_funded      NUMBER;
    v_count           NUMBER;
BEGIN
    -- Validate lender
    SELECT COUNT(*) INTO v_count
    FROM users
    WHERE user_id = p_lender_id AND role = 'lender';

    IF v_count = 0 THEN
        RAISE_APPLICATION_ERROR(-20004, 'Invalid lender ID.');
    END IF;

    -- Lock loan row to prevent race conditions
    SELECT loan_id, amount, funded_amount, status, borrower_id
    INTO v_loan_id, v_loan_amount, v_funded_amount, v_loan_status, v_borrower_id
    -- FIX: ^ was "v_loan_amount, v_loan_amount, ..." before. Now each column
    -- maps to its own correctly-named variable.
    FROM loans
    WHERE loan_id = p_loan_id
    FOR UPDATE;

    IF v_loan_status != 'pending' THEN
        RAISE_APPLICATION_ERROR(-20005, 'Loan is not open for funding. Status: ' || v_loan_status);
    END IF;

    IF v_borrower_id = p_lender_id THEN
        RAISE_APPLICATION_ERROR(-20006, 'Borrower cannot fund their own loan.');
    END IF;

    SELECT COUNT(*) INTO v_already_funded
    FROM investments
    WHERE loan_id = p_loan_id AND lender_id = p_lender_id;

    IF v_already_funded > 0 THEN
        RAISE_APPLICATION_ERROR(-20007, 'You have already funded this loan.');
    END IF;

    v_new_funded := v_funded_amount + p_amount;
    IF v_new_funded > v_loan_amount THEN
        RAISE_APPLICATION_ERROR(-20008,
            'Funding amount exceeds remaining needed. Remaining: Rs.'
            || (v_loan_amount - v_funded_amount));
    END IF;

    SELECT wallet_balance INTO v_lender_balance
    FROM users WHERE user_id = p_lender_id;

    IF v_lender_balance < p_amount THEN
        RAISE_APPLICATION_ERROR(-20009, 'Insufficient wallet balance.');
    END IF;

    -- Deduct from lender
    UPDATE users
    SET wallet_balance = wallet_balance - p_amount
    WHERE user_id = p_lender_id;

    -- Credit to borrower
    UPDATE users
    SET wallet_balance = wallet_balance + p_amount
    WHERE user_id = v_borrower_id;

    -- Record investment
    INSERT INTO investments (invest_id, loan_id, lender_id, amount)
    VALUES (seq_invest_id.NEXTVAL, p_loan_id, p_lender_id, p_amount);

    -- Update funded_amount (trigger handles status change if fully funded)
    UPDATE loans
    SET funded_amount = v_new_funded
    WHERE loan_id = p_loan_id;

    -- Transaction records
    INSERT INTO transactions (txn_id, user_id, txn_type, amount, description)
    VALUES (seq_txn_id.NEXTVAL, p_lender_id, 'loan_funded', p_amount,
            'Funded loan #' || p_loan_id);

    INSERT INTO transactions (txn_id, user_id, txn_type, amount, description)
    VALUES (seq_txn_id.NEXTVAL, v_borrower_id, 'deposit', p_amount,
            'Loan #' || p_loan_id || ' funded');

    COMMIT;
EXCEPTION
    WHEN OTHERS THEN
        ROLLBACK;
        RAISE;
END fund_loan;
/


-- ============================================================
-- PROCEDURE 4: make_repayment
-- ============================================================

CREATE OR REPLACE PROCEDURE make_repayment(
    p_borrower_id NUMBER,
    p_loan_id     NUMBER,
    p_amount      NUMBER
)
AS
    v_loan_status    VARCHAR2(20);
    v_due_date       DATE;
    v_wallet_balance NUMBER;
    v_is_late        CHAR(1);
    v_penalty        NUMBER := 0;
    v_loan_amount    NUMBER;
    v_emi_amount     NUMBER;
    v_count          NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_count
    FROM loans
    WHERE loan_id = p_loan_id
      AND borrower_id = p_borrower_id
      AND status IN ('active', 'funded');

    IF v_count = 0 THEN
        RAISE_APPLICATION_ERROR(-20010, 'No active loan found for this borrower.');
    END IF;

    SELECT status, due_date, amount, emi_amount
    INTO v_loan_status, v_due_date, v_loan_amount, v_emi_amount
    FROM loans WHERE loan_id = p_loan_id;

    SELECT wallet_balance INTO v_wallet_balance
    FROM users WHERE user_id = p_borrower_id;

    IF v_wallet_balance < p_amount THEN
        RAISE_APPLICATION_ERROR(-20011, 'Insufficient wallet balance for repayment.');
    END IF;

    -- Check if late
    IF SYSDATE > v_due_date THEN
        v_is_late := 'Y';
        v_penalty := ROUND(v_emi_amount * 0.02, 2);
    ELSE
        v_is_late := 'N';
    END IF;

    IF v_wallet_balance < (p_amount + v_penalty) THEN
        RAISE_APPLICATION_ERROR(-20012,
            'Insufficient balance including penalty of Rs.' || v_penalty);
    END IF;

    -- Deduct from borrower
    UPDATE users
    SET wallet_balance = wallet_balance - p_amount - v_penalty
    WHERE user_id = p_borrower_id;

    -- Record repayment (trigger will update credit score)
    INSERT INTO repayments (
        repay_id, loan_id, borrower_id,
        amount_paid, due_date, is_late, penalty_amount
    )
    VALUES (
        seq_repay_id.NEXTVAL, p_loan_id, p_borrower_id,
        p_amount, v_due_date, v_is_late, v_penalty
    );

    -- Transaction records
    INSERT INTO transactions (txn_id, user_id, txn_type, amount, description)
    VALUES (seq_txn_id.NEXTVAL, p_borrower_id, 'repayment', p_amount,
            'EMI repayment for loan #' || p_loan_id);

    IF v_penalty > 0 THEN
        INSERT INTO transactions (txn_id, user_id, txn_type, amount, description)
        VALUES (seq_txn_id.NEXTVAL, p_borrower_id, 'penalty', v_penalty,
                'Late payment penalty for loan #' || p_loan_id);
    END IF;

    -- Check if loan is fully repaid using cursor
    DECLARE
        CURSOR c_repayments IS
            SELECT SUM(amount_paid) AS total_paid
            FROM repayments
            WHERE loan_id = p_loan_id;
        v_total NUMBER := 0;
    BEGIN
        FOR r IN c_repayments LOOP
            v_total := NVL(r.total_paid, 0);
        END LOOP;

        IF v_total >= v_loan_amount THEN
            UPDATE loans SET status = 'completed' WHERE loan_id = p_loan_id;
            INSERT INTO notifications (notif_id, user_id, message)
            VALUES (seq_notif_id.NEXTVAL, p_borrower_id,
                    'Congratulations! Loan #' || p_loan_id || ' is fully repaid.');
        ELSE
            UPDATE loans
            SET due_date = ADD_MONTHS(v_due_date, 1)
            WHERE loan_id = p_loan_id;
        END IF;
    END;

    COMMIT;
EXCEPTION
    WHEN OTHERS THEN
        ROLLBACK;
        RAISE;
END make_repayment;
/


-- ============================================================
-- PROCEDURE 5: mark_loan_defaulted
-- ============================================================

CREATE OR REPLACE PROCEDURE mark_loan_defaulted(
    p_loan_id NUMBER
)
AS
    v_borrower_id NUMBER;
    v_loan_status VARCHAR2(20);
    v_due_date    DATE;
BEGIN
    SELECT borrower_id, status, due_date
    INTO v_borrower_id, v_loan_status, v_due_date
    FROM loans WHERE loan_id = p_loan_id;

    IF v_loan_status NOT IN ('active', 'funded') THEN
        RAISE_APPLICATION_ERROR(-20013, 'Loan is not in an active state.');
    END IF;

    IF SYSDATE <= v_due_date THEN
        RAISE_APPLICATION_ERROR(-20014, 'Loan is not yet overdue.');
    END IF;

    UPDATE loans SET status = 'defaulted' WHERE loan_id = p_loan_id;

    UPDATE users
    SET credit_score = GREATEST(300, credit_score - 50)
    WHERE user_id = v_borrower_id;

    INSERT INTO notifications (notif_id, user_id, message)
    VALUES (seq_notif_id.NEXTVAL, v_borrower_id,
            'ALERT: Your loan #' || p_loan_id
            || ' has been marked as DEFAULTED. Your credit score has been reduced.');

    INSERT INTO transactions (txn_id, user_id, txn_type, amount, description)
    VALUES (seq_txn_id.NEXTVAL, v_borrower_id, 'penalty', 0,
            'Default penalty recorded for loan #' || p_loan_id);

    COMMIT;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        ROLLBACK;
        RAISE_APPLICATION_ERROR(-20015, 'Loan not found: ' || p_loan_id);
    WHEN OTHERS THEN
        ROLLBACK;
        RAISE;
END mark_loan_defaulted;
/


-- ============================================================
-- PROCEDURE 6: deposit_to_wallet
-- ============================================================

CREATE OR REPLACE PROCEDURE deposit_to_wallet(
    p_user_id NUMBER,
    p_amount  NUMBER
)
AS
    v_count NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_count FROM users WHERE user_id = p_user_id;

    IF v_count = 0 THEN
        RAISE_APPLICATION_ERROR(-20016, 'User not found.');
    END IF;

    IF p_amount <= 0 THEN
        RAISE_APPLICATION_ERROR(-20017, 'Deposit amount must be positive.');
    END IF;

    UPDATE users
    SET wallet_balance = wallet_balance + p_amount
    WHERE user_id = p_user_id;

    INSERT INTO transactions (txn_id, user_id, txn_type, amount, description)
    VALUES (seq_txn_id.NEXTVAL, p_user_id, 'deposit', p_amount,
            'Wallet top-up of Rs.' || p_amount);

    COMMIT;
EXCEPTION
    WHEN OTHERS THEN
        ROLLBACK;
        RAISE;
END deposit_to_wallet;
/


-- ============================================================
-- PROCEDURE 7: update_kyc_status
-- ============================================================

CREATE OR REPLACE PROCEDURE update_kyc_status(
    p_admin_id NUMBER,
    p_user_id  NUMBER,
    p_status   VARCHAR2
)
AS
    v_role VARCHAR2(20);
BEGIN
    SELECT role INTO v_role FROM users WHERE user_id = p_admin_id;

    IF v_role != 'admin' THEN
        RAISE_APPLICATION_ERROR(-20018, 'Only admins can update KYC status.');
    END IF;

    IF p_status NOT IN ('verified', 'rejected') THEN
        RAISE_APPLICATION_ERROR(-20019, 'Invalid KYC status. Use verified or rejected.');
    END IF;

    UPDATE users SET kyc_status = p_status WHERE user_id = p_user_id;

    INSERT INTO notifications (notif_id, user_id, message)
    VALUES (seq_notif_id.NEXTVAL, p_user_id,
            'Your KYC status has been updated to: ' || p_status);

    COMMIT;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        ROLLBACK;
        RAISE_APPLICATION_ERROR(-20020, 'Admin or user not found.');
    WHEN OTHERS THEN
        ROLLBACK;
        RAISE;
END update_kyc_status;
/
