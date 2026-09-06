-- ============================================================
-- FILE: tables.sql
-- PROJECT: Peer-to-Peer Lending Platform
-- FIX #5: Added DROP SEQUENCE blocks so re-running this file
--         doesn't crash with "sequence already exists"
-- ============================================================

-- Drop tables first (child tables before parent)
BEGIN EXECUTE IMMEDIATE 'DROP TABLE notifications CASCADE CONSTRAINTS'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP TABLE transactions CASCADE CONSTRAINTS';  EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP TABLE repayments CASCADE CONSTRAINTS';    EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP TABLE investments CASCADE CONSTRAINTS';   EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP TABLE loans CASCADE CONSTRAINTS';         EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP TABLE users CASCADE CONSTRAINTS';         EXCEPTION WHEN OTHERS THEN NULL; END;
/

-- FIX #5: Drop sequences before recreating them
-- Without this, re-running tables.sql gives "ORA-00955: name already used by existing object"
BEGIN EXECUTE IMMEDIATE 'DROP SEQUENCE seq_user_id';   EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP SEQUENCE seq_loan_id';   EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP SEQUENCE seq_invest_id'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP SEQUENCE seq_repay_id';  EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP SEQUENCE seq_txn_id';    EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP SEQUENCE seq_notif_id';  EXCEPTION WHEN OTHERS THEN NULL; END;
/

-- Recreate sequences starting from 1
CREATE SEQUENCE seq_user_id   START WITH 1 INCREMENT BY 1 NOCACHE;
CREATE SEQUENCE seq_loan_id   START WITH 1 INCREMENT BY 1 NOCACHE;
CREATE SEQUENCE seq_invest_id START WITH 1 INCREMENT BY 1 NOCACHE;
CREATE SEQUENCE seq_repay_id  START WITH 1 INCREMENT BY 1 NOCACHE;
CREATE SEQUENCE seq_txn_id    START WITH 1 INCREMENT BY 1 NOCACHE;
CREATE SEQUENCE seq_notif_id  START WITH 1 INCREMENT BY 1 NOCACHE;


-- ============================================================
-- USERS TABLE
-- ============================================================

CREATE TABLE users (
    user_id        NUMBER          PRIMARY KEY,
    name           VARCHAR2(100)   NOT NULL,
    email          VARCHAR2(150)   NOT NULL,
    password_hash  VARCHAR2(256)   NOT NULL,
    role           VARCHAR2(20)    NOT NULL,
    credit_score   NUMBER(5,2)     DEFAULT 600,   -- trigger sets this; default is fallback
    wallet_balance NUMBER(15,2)    DEFAULT 0,
    kyc_status     VARCHAR2(20)    DEFAULT 'pending',
    created_at     TIMESTAMP       DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT uq_user_email    UNIQUE (email),
    CONSTRAINT chk_user_role    CHECK (role IN ('borrower', 'lender', 'admin')),
    CONSTRAINT chk_credit_score CHECK (credit_score BETWEEN 300 AND 900),
    CONSTRAINT chk_wallet_bal   CHECK (wallet_balance >= 0),
    CONSTRAINT chk_kyc_status   CHECK (kyc_status IN ('pending', 'verified', 'rejected'))
);

CREATE INDEX idx_users_email ON users(email);
CREATE INDEX idx_users_role  ON users(role);


-- ============================================================
-- LOANS TABLE
-- ============================================================

CREATE TABLE loans (
    loan_id         NUMBER        PRIMARY KEY,
    borrower_id     NUMBER        NOT NULL,
    amount          NUMBER(15,2)  NOT NULL,
    purpose         VARCHAR2(300) NOT NULL,
    duration_months NUMBER(3)     NOT NULL,
    interest_rate   NUMBER(5,2),
    emi_amount      NUMBER(15,2),
    funded_amount   NUMBER(15,2)  DEFAULT 0,
    status          VARCHAR2(20)  DEFAULT 'pending',
    risk_level      VARCHAR2(10),
    created_at      TIMESTAMP     DEFAULT CURRENT_TIMESTAMP,
    funded_at       TIMESTAMP,
    due_date        DATE,

    CONSTRAINT fk_loan_borrower FOREIGN KEY (borrower_id) REFERENCES users(user_id),
    CONSTRAINT chk_loan_amount   CHECK (amount > 0),
    CONSTRAINT chk_loan_duration CHECK (duration_months BETWEEN 1 AND 120),
    CONSTRAINT chk_loan_status   CHECK (status IN ('pending','funded','active','completed','defaulted')),
    CONSTRAINT chk_loan_risk     CHECK (risk_level IN ('low','medium','high'))
);

CREATE INDEX idx_loans_borrower ON loans(borrower_id);
CREATE INDEX idx_loans_status   ON loans(status);
CREATE INDEX idx_loans_risk     ON loans(risk_level);


-- ============================================================
-- INVESTMENTS TABLE
-- ============================================================

CREATE TABLE investments (
    invest_id   NUMBER       PRIMARY KEY,
    loan_id     NUMBER       NOT NULL,
    lender_id   NUMBER       NOT NULL,
    amount      NUMBER(15,2) NOT NULL,
    invested_at TIMESTAMP    DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT fk_invest_loan   FOREIGN KEY (loan_id)   REFERENCES loans(loan_id),
    CONSTRAINT fk_invest_lender FOREIGN KEY (lender_id) REFERENCES users(user_id),
    CONSTRAINT uq_invest_loan_lender UNIQUE (loan_id, lender_id),
    CONSTRAINT chk_invest_amount CHECK (amount > 0)
);

CREATE INDEX idx_invest_loan   ON investments(loan_id);
CREATE INDEX idx_invest_lender ON investments(lender_id);


-- ============================================================
-- REPAYMENTS TABLE
-- ============================================================

CREATE TABLE repayments (
    repay_id       NUMBER       PRIMARY KEY,
    loan_id        NUMBER       NOT NULL,
    borrower_id    NUMBER       NOT NULL,
    amount_paid    NUMBER(15,2) NOT NULL,
    payment_date   TIMESTAMP    DEFAULT CURRENT_TIMESTAMP,
    due_date       DATE,
    is_late        CHAR(1)      DEFAULT 'N',
    penalty_amount NUMBER(15,2) DEFAULT 0,

    CONSTRAINT fk_repay_loan     FOREIGN KEY (loan_id)     REFERENCES loans(loan_id),
    CONSTRAINT fk_repay_borrower FOREIGN KEY (borrower_id) REFERENCES users(user_id),
    CONSTRAINT chk_repay_amount  CHECK (amount_paid > 0),
    CONSTRAINT chk_repay_is_late CHECK (is_late IN ('Y', 'N'))
);

CREATE INDEX idx_repay_loan     ON repayments(loan_id);
CREATE INDEX idx_repay_borrower ON repayments(borrower_id);


-- ============================================================
-- TRANSACTIONS TABLE
-- ============================================================

CREATE TABLE transactions (
    txn_id      NUMBER        PRIMARY KEY,
    user_id     NUMBER        NOT NULL,
    txn_type    VARCHAR2(30)  NOT NULL,
    amount      NUMBER(15,2)  NOT NULL,
    description VARCHAR2(300),
    created_at  TIMESTAMP     DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT fk_txn_user FOREIGN KEY (user_id)
        REFERENCES users(user_id),

    CONSTRAINT chk_txn_type CHECK (txn_type IN (
        'deposit',
        'withdrawal',
        'loan_funded',
        'repayment',
        'penalty',
        'interest'
    ))
);

CREATE INDEX idx_txn_user ON transactions(user_id);


-- ============================================================
-- NOTIFICATIONS TABLE
-- ============================================================

CREATE TABLE notifications (
    notif_id   NUMBER        PRIMARY KEY,
    user_id    NUMBER        NOT NULL,
    message    VARCHAR2(500) NOT NULL,
    is_read    CHAR(1)       DEFAULT 'N',
    created_at TIMESTAMP     DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT fk_notif_user FOREIGN KEY (user_id) REFERENCES users(user_id),
    CONSTRAINT chk_notif_read CHECK (is_read IN ('Y', 'N'))
);

CREATE INDEX idx_notif_user    ON notifications(user_id);
CREATE INDEX idx_notif_is_read ON notifications(is_read);

COMMIT;
