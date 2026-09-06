# 💰 P2P Lending Platform — DBMS Project

A complete Peer-to-Peer Lending Platform built with:
- **Oracle Database** (stored procedures, functions, triggers, cursors)
- **Python Flask** (REST API backend)
- **Streamlit** (frontend UI)

---

## 📁 Project Structure

```
p2p_lending/
├── database/
│   ├── tables.sql        ← All tables, sequences, constraints, indexes
│   ├── functions.sql     ← Oracle functions (interest, risk, credit score)
│   ├── procedures.sql    ← Stored procedures (register, loan, repay, fund)
│   ├── triggers.sql      ← Auto-triggers (credit score, notifications)
│   └── sample_data.sql   ← Demo data to test with
│
├── backend/
│   ├── app.py            ← Flask app entry point
│   ├── db_connection.py  ← Oracle connection helpers
│   └── api_routes.py     ← All REST API routes
│
├── frontend/
│   └── streamlit_app.py  ← Full Streamlit UI
│
├── requirements.txt
└── README.md
```

---

## ⚙️ Prerequisites

1. **Oracle Database XE 21c** (or higher) installed locally
   - Download: https://www.oracle.com/database/technologies/xe-downloads.html
2. **Python 3.10+** installed
3. **Oracle Instant Client** (needed by `oracledb` in thick mode — optional for thin mode)

---

## 🚀 Setup Instructions

### Step 1: Install Python dependencies

```bash
pip install -r requirements.txt
```

### Step 2: Set up Oracle Database

Open **SQL*Plus** or **SQL Developer** and connect as SYSDBA:

```sql
-- Create a user/schema for the project
CREATE USER p2p_user IDENTIFIED BY p2p_pass;
GRANT CONNECT, RESOURCE, DBA TO p2p_user;
```

Then connect as `p2p_user` and run the SQL files **in this exact order**:

```sql
-- 1. Create tables and sequences
@database/tables.sql

-- 2. Create functions (procedures depend on these)
@database/functions.sql

-- 3. Create stored procedures
@database/procedures.sql

-- 4. Create triggers
@database/triggers.sql

-- 5. Insert sample data
@database/sample_data.sql
```

### Step 3: Configure database connection

Edit `backend/db_connection.py` and update the `DB_CONFIG`:

```python
DB_CONFIG = {
    "user":     "p2p_user",
    "password": "p2p_pass",
    "dsn":      "localhost:1521/XEPDB1",  # Change XEPDB1 to your service name
}
```

To find your Oracle service name, run in SQL*Plus:
```sql
SELECT value FROM v$parameter WHERE name = 'service_names';
```

Or use environment variables:
```bash
export DB_USER=p2p_user
export DB_PASSWORD=p2p_pass
export DB_DSN=localhost:1521/XEPDB1
```

### Step 4: Start the Flask backend

```bash
cd backend
python app.py
```

You should see:
```
Starting P2P Lending Backend...
API available at: http://localhost:5001/api
 * Running on http://0.0.0.0:5001
```

### Step 5: Start the Streamlit frontend

Open a **new terminal**:

```bash
cd frontend
streamlit run streamlit_app.py
```

Streamlit will open automatically at: **http://localhost:8501**

---

## 🔑 Sample Login Credentials

All sample users have the password: `password123`

| Name         | Email                  | Role     | Notes                    |
|--------------|------------------------|----------|--------------------------|
| Admin User   | admin@p2plend.com      | admin    | Full platform access     |
| Priya Sharma | priya@example.com      | borrower | Good credit (750), verified |
| Rajan Kumar  | rajan@example.com      | borrower | Medium credit (620)      |
| Meena Patel  | meena@example.com      | borrower | KYC pending              |
| Suresh Mehta | suresh@example.com     | lender   | Rs.5 lakh wallet         |
| Deepa Rao    | deepa@example.com      | lender   | Rs.2 lakh wallet         |

---

## 🛠️ API Endpoints

| Method | Endpoint                            | Description              |
|--------|-------------------------------------|--------------------------|
| POST   | /api/register                       | Register new user        |
| POST   | /api/login                          | Login                    |
| GET    | /api/user/{id}                      | Get user profile         |
| POST   | /api/user/{id}/deposit              | Add to wallet            |
| GET    | /api/loans?status=&risk=            | List loans (with filter) |
| POST   | /api/loan/create                    | Borrower creates loan    |
| POST   | /api/loan/fund                      | Lender funds a loan      |
| POST   | /api/repayment                      | Make repayment           |
| GET    | /api/borrower/{id}/loans            | Borrower's loans         |
| GET    | /api/lender/{id}/investments        | Lender's investments     |
| GET    | /api/user/{id}/notifications        | User notifications       |
| POST   | /api/loan/{id}/default              | Admin: mark as defaulted |
| GET    | /api/admin/analytics                | Platform analytics       |

---

## 🔬 Oracle Features Used

| Feature          | Where Used                                                         |
|------------------|--------------------------------------------------------------------|
| Stored Procedures| `register_user`, `create_loan_request`, `fund_loan`, `make_repayment`, `mark_loan_defaulted` |
| Functions        | `calculate_interest_rate`, `classify_risk`, `calculate_credit_score`, `get_outstanding_balance` |
| Triggers         | Auto credit score, loan status update, notifications on funding/default |
| Cursors          | Iterating repayments in `calculate_credit_score` and `get_outstanding_balance` |
| Exception Handling| All procedures use `RAISE_APPLICATION_ERROR` with custom codes |
| Constraints      | CHECK, UNIQUE, FK on all tables |
| Indexes          | On email, status, risk_level, user_id for fast lookups |
| Transactions     | COMMIT/ROLLBACK in all procedures |
| Sequences        | For all primary key IDs |

---

## ❗ Common Errors & Fixes

**`Cannot connect to backend`** — Make sure Flask is running on port 5000.

**`ORA-01017: invalid username/password`** — Check DB_CONFIG credentials.

**`ORA-12541: TNS: No listener`** — Oracle service is not running. Start it:
```bash
# Windows
net start OracleServiceXE

# Linux
sudo systemctl start oracle-xe-21c
```

**`KYC not verified`** — Login as admin and verify the borrower's KYC from Admin Dashboard > Manage Users.

---

## 👨‍💻 Project by

2nd Year CS Student — DBMS Project
Oracle + Flask + Streamlit
