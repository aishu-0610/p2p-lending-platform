-- ============================================================
-- FILE: functions.sql
-- PROJECT: Peer-to-Peer Lending Platform
-- PURPOSE: Reusable functions for calculations
-- ============================================================


-- ============================================================
-- FUNCTION 1: calculate_interest_rate
-- Returns annual interest rate based on credit score,
-- loan amount, and duration
-- ============================================================

CREATE OR REPLACE FUNCTION calculate_interest_rate(
    p_credit_score NUMBER,
    p_amount       NUMBER,
    p_duration     NUMBER
) RETURN NUMBER
AS
    v_base_rate    NUMBER;
    v_amount_adj   NUMBER := 0;
    v_duration_adj NUMBER := 0;
    v_final_rate   NUMBER;
BEGIN
    -- Base rate from credit score (higher score = lower rate)
    IF    p_credit_score >= 750 THEN v_base_rate := 8.0;   -- Low risk
    ELSIF p_credit_score >= 650 THEN v_base_rate := 12.0;  -- Medium risk
    ELSIF p_credit_score >= 550 THEN v_base_rate := 16.0;  -- Medium-high risk
    ELSE                              v_base_rate := 22.0;  -- High risk
    END IF;

    -- Adjust for large loan amounts (higher amount = slightly higher rate)
    IF    p_amount > 500000 THEN v_amount_adj := 2.0;
    ELSIF p_amount > 100000 THEN v_amount_adj := 1.0;
    ELSIF p_amount > 50000  THEN v_amount_adj := 0.5;
    ELSE                          v_amount_adj := 0.0;
    END IF;

    -- Adjust for longer duration (longer = slightly higher rate)
    IF    p_duration > 48 THEN v_duration_adj := 1.5;
    ELSIF p_duration > 24 THEN v_duration_adj := 0.5;
    ELSE                        v_duration_adj := 0.0;
    END IF;

    v_final_rate := v_base_rate + v_amount_adj + v_duration_adj;

    -- Cap interest rate between 6% and 30%
    v_final_rate := GREATEST(6.0, LEAST(30.0, v_final_rate));

    RETURN ROUND(v_final_rate, 2);

EXCEPTION
    WHEN OTHERS THEN
        RETURN 15.0;  -- Default fallback rate
END calculate_interest_rate;
/


-- ============================================================
-- FUNCTION 2: classify_risk
-- Returns 'low', 'medium', or 'high' based on
-- credit score and loan amount
-- ============================================================

CREATE OR REPLACE FUNCTION classify_risk(
    p_credit_score NUMBER,
    p_loan_amount  NUMBER
) RETURN VARCHAR2
AS
    v_score_category VARCHAR2(10);
    v_amount_risk    NUMBER;
    v_risk_level     VARCHAR2(10);
BEGIN
    -- Classify by credit score
    IF    p_credit_score >= 700 THEN v_score_category := 'low';
    ELSIF p_credit_score >= 580 THEN v_score_category := 'medium';
    ELSE                              v_score_category := 'high';
    END IF;

    -- Add amount factor (larger loans are riskier)
    IF    p_loan_amount > 300000 THEN v_amount_risk := 2;
    ELSIF p_loan_amount > 100000 THEN v_amount_risk := 1;
    ELSE                               v_amount_risk := 0;
    END IF;

    -- Combine score category and amount risk
    IF v_score_category = 'low' AND v_amount_risk <= 1 THEN
        v_risk_level := 'low';
    ELSIF v_score_category = 'high' OR v_amount_risk = 2 THEN
        v_risk_level := 'high';
    ELSE
        v_risk_level := 'medium';
    END IF;

    RETURN v_risk_level;

EXCEPTION
    WHEN OTHERS THEN
        RETURN 'high';  -- Default to high risk on error
END classify_risk;
/


-- ============================================================
-- FUNCTION 3: calculate_credit_score
-- Recalculates credit score for a borrower based on:
-- - repayment history
-- - number of defaults
-- - active loans count
-- Uses a cursor to iterate through repayments
-- ============================================================

CREATE OR REPLACE FUNCTION calculate_credit_score(
    p_borrower_id NUMBER
) RETURN NUMBER
AS
    -- Cursor to loop through all repayments of this borrower
    CURSOR c_repayments IS
        SELECT is_late, penalty_amount
        FROM repayments
        WHERE borrower_id = p_borrower_id;

    v_base_score     NUMBER := 600;
    v_on_time_count  NUMBER := 0;
    v_late_count     NUMBER := 0;
    v_default_count  NUMBER := 0;
    v_total_loans    NUMBER := 0;
    v_completed      NUMBER := 0;
    v_final_score    NUMBER;
BEGIN
    -- Loop through repayments to count on-time vs late
    FOR r IN c_repayments LOOP
        IF r.is_late = 'N' THEN
            v_on_time_count := v_on_time_count + 1;
        ELSE
            v_late_count := v_late_count + 1;
        END IF;
    END LOOP;

    -- Count defaults from loans table
    SELECT COUNT(*) INTO v_default_count
    FROM loans
    WHERE borrower_id = p_borrower_id AND status = 'defaulted';

    -- Count completed loans (good history)
    SELECT COUNT(*) INTO v_completed
    FROM loans
    WHERE borrower_id = p_borrower_id AND status = 'completed';

    -- Calculate score adjustments
    -- +5 for each on-time repayment
    v_final_score := v_base_score + (v_on_time_count * 5);

    -- -10 for each late payment
    v_final_score := v_final_score - (v_late_count * 10);

    -- -50 for each defaulted loan
    v_final_score := v_final_score - (v_default_count * 50);

    -- +30 for each fully completed loan
    v_final_score := v_final_score + (v_completed * 30);

    -- Keep score within valid range 300-900
    v_final_score := GREATEST(300, LEAST(900, v_final_score));

    RETURN v_final_score;

EXCEPTION
    WHEN OTHERS THEN
        RETURN 600;  -- Return default score on error
END calculate_credit_score;
/


-- ============================================================
-- FUNCTION 4: get_outstanding_balance
-- Uses a cursor to compute how much is still owed
-- for a given loan
-- ============================================================

CREATE OR REPLACE FUNCTION get_outstanding_balance(
    p_loan_id NUMBER
) RETURN NUMBER
AS
    -- Cursor to iterate through all repayments for the loan
    CURSOR c_repay IS
        SELECT amount_paid
        FROM repayments
        WHERE loan_id = p_loan_id;

    v_loan_amount  NUMBER;
    v_total_paid   NUMBER := 0;
    v_outstanding  NUMBER;
BEGIN
    -- Get original loan amount
    SELECT amount INTO v_loan_amount
    FROM loans
    WHERE loan_id = p_loan_id;

    -- Sum all payments using cursor
    FOR r IN c_repay LOOP
        v_total_paid := v_total_paid + r.amount_paid;
    END LOOP;

    -- Outstanding = original amount - what was paid
    v_outstanding := v_loan_amount - v_total_paid;

    -- Can't be negative (overpaid edge case)
    RETURN GREATEST(0, v_outstanding);

EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN -1;  -- Loan not found
    WHEN OTHERS THEN
        RETURN -1;
END get_outstanding_balance;
/


-- ============================================================
-- FUNCTION 5: get_user_loan_count
-- Returns total number of loans for a given user
-- (active, pending, completed)
-- ============================================================

CREATE OR REPLACE FUNCTION get_user_loan_count(
    p_user_id NUMBER,
    p_status  VARCHAR2 DEFAULT NULL
) RETURN NUMBER
AS
    v_count NUMBER;
BEGIN
    IF p_status IS NULL THEN
        -- Count all loans regardless of status
        SELECT COUNT(*) INTO v_count
        FROM loans
        WHERE borrower_id = p_user_id;
    ELSE
        -- Count only specific status
        SELECT COUNT(*) INTO v_count
        FROM loans
        WHERE borrower_id = p_user_id AND status = p_status;
    END IF;

    RETURN v_count;

EXCEPTION
    WHEN OTHERS THEN
        RETURN 0;
END get_user_loan_count;
/
