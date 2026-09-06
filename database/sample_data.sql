-- ============================================================
-- FILE: sample_data.sql
-- FIX #6: Replaced hardcoded IDs (user_id=5, loan_id=1 etc.)
--         with subqueries that look up the correct IDs by
--         email/purpose. This way it works even if sequences
--         don't start at 1 (e.g. after multiple re-runs).
-- Password for all users: password123
-- SHA256: ef92b778bafe771e89245b89ecbc08a44a4e166c06659911881f383d4473e94f
-- ============================================================

-- ============================================================
-- USERS
-- ============================================================

INSERT INTO users (user_id, name, email, password_hash, role, credit_score, wallet_balance, kyc_status)
VALUES (seq_user_id.NEXTVAL, 'Admin User',    'admin@p2plend.com',
        'ef92b778bafe771e89245b89ecbc08a44a4e166c06659911881f383d4473e94f',
        'admin', 700, 0, 'verified');

INSERT INTO users (user_id, name, email, password_hash, role, credit_score, wallet_balance, kyc_status)
VALUES (seq_user_id.NEXTVAL, 'Priya Sharma',  'priya@example.com',
        'ef92b778bafe771e89245b89ecbc08a44a4e166c06659911881f383d4473e94f',
        'borrower', 750, 15000, 'verified');

INSERT INTO users (user_id, name, email, password_hash, role, credit_score, wallet_balance, kyc_status)
VALUES (seq_user_id.NEXTVAL, 'Rajan Kumar',   'rajan@example.com',
        'ef92b778bafe771e89245b89ecbc08a44a4e166c06659911881f383d4473e94f',
        'borrower', 620, 5000, 'verified');

INSERT INTO users (user_id, name, email, password_hash, role, credit_score, wallet_balance, kyc_status)
VALUES (seq_user_id.NEXTVAL, 'Meena Patel',   'meena@example.com',
        'ef92b778bafe771e89245b89ecbc08a44a4e166c06659911881f383d4473e94f',
        'borrower', 600, 2000, 'pending');

INSERT INTO users (user_id, name, email, password_hash, role, credit_score, wallet_balance, kyc_status)
VALUES (seq_user_id.NEXTVAL, 'Suresh Mehta',  'suresh@example.com',
        'ef92b778bafe771e89245b89ecbc08a44a4e166c06659911881f383d4473e94f',
        'lender', 800, 500000, 'verified');

INSERT INTO users (user_id, name, email, password_hash, role, credit_score, wallet_balance, kyc_status)
VALUES (seq_user_id.NEXTVAL, 'Deepa Rao',     'deepa@example.com',
        'ef92b778bafe771e89245b89ecbc08a44a4e166c06659911881f383d4473e94f',
        'lender', 780, 200000, 'verified');

COMMIT;

-- ============================================================
-- LOANS (use subqueries to look up borrower_id by email)
-- ============================================================

-- Loan 1: Priya's active loan (fully funded)
INSERT INTO loans (loan_id, borrower_id, amount, purpose, duration_months,
                   interest_rate, emi_amount, funded_amount, status, risk_level, due_date)
VALUES (
    seq_loan_id.NEXTVAL,
    (SELECT user_id FROM users WHERE email = 'priya@example.com'),
    100000, 'Home renovation and kitchen upgrade', 12,
    9.5, 8745.00, 100000, 'active', 'low', ADD_MONTHS(SYSDATE, 11)
);

-- Loan 2: Rajan's partially funded pending loan
INSERT INTO loans (loan_id, borrower_id, amount, purpose, duration_months,
                   interest_rate, emi_amount, funded_amount, status, risk_level, due_date)
VALUES (
    seq_loan_id.NEXTVAL,
    (SELECT user_id FROM users WHERE email = 'rajan@example.com'),
    50000, 'Small business expansion - buy new equipment', 6,
    14.5, 8912.00, 20000, 'pending', 'medium', ADD_MONTHS(SYSDATE, 6)
);

-- Loan 3: Priya's second loan - pending
INSERT INTO loans (loan_id, borrower_id, amount, purpose, duration_months,
                   interest_rate, emi_amount, funded_amount, status, risk_level, due_date)
VALUES (
    seq_loan_id.NEXTVAL,
    (SELECT user_id FROM users WHERE email = 'priya@example.com'),
    200000, 'Higher education fees for Masters program', 24,
    10.5, 9281.00, 0, 'pending', 'medium', ADD_MONTHS(SYSDATE, 24)
);

-- Loan 4: Rajan's defaulted loan
INSERT INTO loans (loan_id, borrower_id, amount, purpose, duration_months,
                   interest_rate, emi_amount, funded_amount, status, risk_level, due_date)
VALUES (
    seq_loan_id.NEXTVAL,
    (SELECT user_id FROM users WHERE email = 'rajan@example.com'),
    30000, 'Medical emergency expenses', 3,
    18.0, 10500.00, 30000, 'defaulted', 'high', ADD_MONTHS(SYSDATE, -2)
);

COMMIT;

-- ============================================================
-- INVESTMENTS
-- FIX #6: Use subqueries to find loan_id and lender_id
--         instead of hardcoded numbers like (1, 5, 60000)
-- ============================================================

-- Suresh funded Rs.60k of Priya's home renovation loan
INSERT INTO investments (invest_id, loan_id, lender_id, amount)
VALUES (
    seq_invest_id.NEXTVAL,
    (SELECT loan_id FROM loans WHERE purpose = 'Home renovation and kitchen upgrade'),
    (SELECT user_id FROM users WHERE email = 'suresh@example.com'),
    60000
);

-- Deepa funded Rs.40k of the same loan
INSERT INTO investments (invest_id, loan_id, lender_id, amount)
VALUES (
    seq_invest_id.NEXTVAL,
    (SELECT loan_id FROM loans WHERE purpose = 'Home renovation and kitchen upgrade'),
    (SELECT user_id FROM users WHERE email = 'deepa@example.com'),
    40000
);

-- Suresh partially funded Rajan's business loan
INSERT INTO investments (invest_id, loan_id, lender_id, amount)
VALUES (
    seq_invest_id.NEXTVAL,
    (SELECT loan_id FROM loans WHERE purpose = 'Small business expansion - buy new equipment'),
    (SELECT user_id FROM users WHERE email = 'suresh@example.com'),
    20000
);

-- Deepa funded Rajan's defaulted medical loan
INSERT INTO investments (invest_id, loan_id, lender_id, amount)
VALUES (
    seq_invest_id.NEXTVAL,
    (SELECT loan_id FROM loans WHERE purpose = 'Medical emergency expenses'),
    (SELECT user_id FROM users WHERE email = 'deepa@example.com'),
    30000
);

COMMIT;

-- ============================================================
-- REPAYMENTS (Priya made 3 EMI payments on her home loan)
-- ============================================================

INSERT INTO repayments (repay_id, loan_id, borrower_id, amount_paid, due_date, is_late, penalty_amount)
VALUES (
    seq_repay_id.NEXTVAL,
    (SELECT loan_id FROM loans WHERE purpose = 'Home renovation and kitchen upgrade'),
    (SELECT user_id FROM users WHERE email = 'priya@example.com'),
    8745.00, ADD_MONTHS(SYSDATE, -10), 'N', 0
);

INSERT INTO repayments (repay_id, loan_id, borrower_id, amount_paid, due_date, is_late, penalty_amount)
VALUES (
    seq_repay_id.NEXTVAL,
    (SELECT loan_id FROM loans WHERE purpose = 'Home renovation and kitchen upgrade'),
    (SELECT user_id FROM users WHERE email = 'priya@example.com'),
    8745.00, ADD_MONTHS(SYSDATE, -9), 'N', 0
);

INSERT INTO repayments (repay_id, loan_id, borrower_id, amount_paid, due_date, is_late, penalty_amount)
VALUES (
    seq_repay_id.NEXTVAL,
    (SELECT loan_id FROM loans WHERE purpose = 'Home renovation and kitchen upgrade'),
    (SELECT user_id FROM users WHERE email = 'priya@example.com'),
    8745.00, ADD_MONTHS(SYSDATE, -8), 'Y', 174.90  -- one late payment
);

COMMIT;

-- ============================================================
-- TRANSACTIONS
-- ============================================================

INSERT INTO transactions (txn_id, user_id, txn_type, amount, description)
VALUES (seq_txn_id.NEXTVAL,
        (SELECT user_id FROM users WHERE email = 'suresh@example.com'),
        'deposit', 500000, 'Initial wallet funding - Suresh');

INSERT INTO transactions (txn_id, user_id, txn_type, amount, description)
VALUES (seq_txn_id.NEXTVAL,
        (SELECT user_id FROM users WHERE email = 'deepa@example.com'),
        'deposit', 200000, 'Initial wallet funding - Deepa');

INSERT INTO transactions (txn_id, user_id, txn_type, amount, description)
VALUES (seq_txn_id.NEXTVAL,
        (SELECT user_id FROM users WHERE email = 'suresh@example.com'),
        'loan_funded', 60000, 'Funded Priya home renovation loan');

INSERT INTO transactions (txn_id, user_id, txn_type, amount, description)
VALUES (seq_txn_id.NEXTVAL,
        (SELECT user_id FROM users WHERE email = 'deepa@example.com'),
        'loan_funded', 40000, 'Funded Priya home renovation loan');

INSERT INTO transactions (txn_id, user_id, txn_type, amount, description)
VALUES (seq_txn_id.NEXTVAL,
        (SELECT user_id FROM users WHERE email = 'priya@example.com'),
        'repayment', 8745.00, 'EMI repayment - Month 1');

INSERT INTO transactions (txn_id, user_id, txn_type, amount, description)
VALUES (seq_txn_id.NEXTVAL,
        (SELECT user_id FROM users WHERE email = 'priya@example.com'),
        'repayment', 8745.00, 'EMI repayment - Month 2');

INSERT INTO transactions (txn_id, user_id, txn_type, amount, description)
VALUES (seq_txn_id.NEXTVAL,
        (SELECT user_id FROM users WHERE email = 'priya@example.com'),
        'repayment', 8745.00, 'EMI repayment - Month 3');

INSERT INTO transactions (txn_id, user_id, txn_type, amount, description)
VALUES (seq_txn_id.NEXTVAL,
        (SELECT user_id FROM users WHERE email = 'priya@example.com'),
        'penalty', 174.90, 'Late payment penalty - Month 3');

COMMIT;

-- ============================================================
-- NOTIFICATIONS
-- ============================================================

INSERT INTO notifications (notif_id, user_id, message)
VALUES (seq_notif_id.NEXTVAL,
        (SELECT user_id FROM users WHERE email = 'priya@example.com'),
        'Your loan has been fully funded! Rs.100000 is now in your wallet.');

INSERT INTO notifications (notif_id, user_id, message)
VALUES (seq_notif_id.NEXTVAL,
        (SELECT user_id FROM users WHERE email = 'suresh@example.com'),
        'Your investment in Priya home loan is active. Expected returns at 9.5%.');

INSERT INTO notifications (notif_id, user_id, message)
VALUES (seq_notif_id.NEXTVAL,
        (SELECT user_id FROM users WHERE email = 'rajan@example.com'),
        'Your loan has received partial funding of Rs.20000.');

INSERT INTO notifications (notif_id, user_id, message)
VALUES (seq_notif_id.NEXTVAL,
        (SELECT user_id FROM users WHERE email = 'deepa@example.com'),
        'ALERT: The medical loan you funded has been marked as DEFAULTED.');

COMMIT;

-- ============================================================
-- VERIFICATION QUERIES
-- Run these in SQL*Plus to confirm everything loaded correctly:
-- ============================================================
-- SELECT user_id, name, role, credit_score, wallet_balance FROM users;
-- SELECT loan_id, borrower_id, amount, funded_amount, status FROM loans;
-- SELECT * FROM investments;
-- SELECT * FROM repayments;
-- SELECT calculate_interest_rate(750, 100000, 12) AS rate FROM dual;
-- SELECT classify_risk(620, 50000) AS risk FROM dual;
-- SELECT get_outstanding_balance((SELECT loan_id FROM loans WHERE purpose LIKE '%Home%')) FROM dual;
