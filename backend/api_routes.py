# ============================================================
# FILE: backend/api_routes.py
# PURPOSE: All REST API endpoints for the P2P platform
# FIXED: Consistent use of get_connection_with_cursor() for
#        procedures with OUT params; proper JSON error handling
# ============================================================

from flask import Blueprint, request, jsonify
import oracledb
import hashlib
from db_connection import (
    get_connection, get_connection_with_cursor,
    execute_query, call_function
)

api = Blueprint("api", __name__)


# ---- Helper: hash password ----
def hash_password(password):
    return hashlib.sha256(password.encode()).hexdigest()


# ---- Helper: clean Oracle error message ----
def clean_oracle_error(e):
    msg = str(e)
    # Oracle errors look like: ORA-20001: ... \nORA-06512: ...
    # We only want the first line (the custom message)
    first_line = msg.split("\n")[0]
    # Strip the ORA-XXXXX: prefix if present
    if ":" in first_line:
        parts = first_line.split(":", 2)
        if len(parts) >= 3:
            return parts[2].strip()
        return parts[-1].strip()
    return first_line.strip()


def error_response(message, status=400):
    return jsonify({"success": False, "error": message}), status


def success_response(data=None, message="OK"):
    resp = {"success": True, "message": message}
    if data is not None:
        resp["data"] = data
    return jsonify(resp), 200


# ============================================================
# AUTH ROUTES
# ============================================================

@api.route("/register", methods=["POST"])
def register():
    """
    POST /api/register
    Body: { name, email, password, role }
    """
    body     = request.get_json(silent=True) or {}
    name     = body.get("name", "").strip()
    email    = body.get("email", "").strip().lower()
    password = body.get("password", "")
    role     = body.get("role", "borrower")

    if not all([name, email, password, role]):
        return error_response("All fields are required.")
    if role not in ("borrower", "lender"):
        return error_response("Role must be 'borrower' or 'lender'.")

    try:
        conn, cursor = get_connection_with_cursor()

        # Create an OUT variable for the new user_id
        out_user_id = cursor.var(oracledb.NUMBER)

        cursor.callproc("register_user", [
            name, email, hash_password(password), role, out_user_id
        ])
        conn.commit()

        new_id = int(out_user_id.getvalue())
        cursor.close()
        conn.close()

        return success_response(
            data={"user_id": new_id},
            message="User registered successfully."
        )

    except oracledb.DatabaseError as e:
        msg = clean_oracle_error(e)
        if "20001" in str(e):
            return error_response("Email already registered.")
        return error_response(f"Database error: {msg}")
    except Exception as e:
        return error_response(str(e), 500)


@api.route("/login", methods=["POST"])
def login():
    """
    POST /api/login
    Body: { email, password }
    """
    body     = request.get_json(silent=True) or {}
    email    = body.get("email", "").strip().lower()
    password = body.get("password", "")

    if not email or not password:
        return error_response("Email and password are required.")

    try:
        rows = execute_query(
            """
            SELECT user_id, name, email, role, credit_score,
                   wallet_balance, kyc_status
            FROM users
            WHERE email = :email AND password_hash = :pwd
            """,
            {"email": email, "pwd": hash_password(password)}
        )

        if not rows:
            return error_response("Invalid email or password.", 401)

        return success_response(data=rows[0], message="Login successful.")

    except Exception as e:
        return error_response(str(e), 500)


# ============================================================
# USER ROUTES
# ============================================================

@api.route("/user/<int:user_id>", methods=["GET"])
def get_user(user_id):
    try:
        rows = execute_query(
            """
            SELECT user_id, name, email, role, credit_score,
                   wallet_balance, kyc_status, created_at
            FROM users WHERE user_id = :uid
            """,
            {"uid": user_id}
        )
        if not rows:
            return error_response("User not found.", 404)
        return success_response(data=rows[0])
    except Exception as e:
        return error_response(str(e), 500)


@api.route("/user/<int:user_id>/deposit", methods=["POST"])
def deposit(user_id):
    body   = request.get_json(silent=True) or {}
    amount = body.get("amount", 0)

    if not amount or float(amount) <= 0:
        return error_response("Amount must be positive.")

    try:
        conn, cursor = get_connection_with_cursor()
        cursor.callproc("deposit_to_wallet", [user_id, float(amount)])
        conn.commit()
        cursor.close()
        conn.close()
        return success_response(message=f"Rs.{amount} deposited successfully.")
    except oracledb.DatabaseError as e:
        print("Oracle error:", e)
        return error_response(str(e))
    except Exception as e:
        return error_response(str(e), 500)


@api.route("/users", methods=["GET"])
def get_all_users():
    try:
        rows = execute_query(
            """
            SELECT user_id, name, email, role, credit_score,
                   wallet_balance, kyc_status, created_at
            FROM users ORDER BY created_at DESC
            """
        )
        return success_response(data=rows)
    except Exception as e:
        return error_response(str(e), 500)


@api.route("/user/<int:user_id>/kyc", methods=["POST"])
def update_kyc(user_id):
    body     = request.get_json(silent=True) or {}
    admin_id = body.get("admin_id")
    status   = body.get("status")

    if not admin_id or not status:
        return error_response("admin_id and status are required.")

    try:
        conn, cursor = get_connection_with_cursor()
        cursor.callproc("update_kyc_status", [admin_id, user_id, status])
        conn.commit()
        cursor.close()
        conn.close()
        return success_response(message=f"KYC status updated to '{status}'.")
    except oracledb.DatabaseError as e:
        msg = str(e)
        if "20018" in msg: return error_response("Only admins can update KYC.")
        if "20019" in msg: return error_response("Invalid KYC status value.")
        return error_response(clean_oracle_error(e))
    except Exception as e:
        return error_response(str(e), 500)


# ============================================================
# LOAN ROUTES
# ============================================================

@api.route("/loan/create", methods=["POST"])
def create_loan():
    """
    POST /api/loan/create
    Body: { borrower_id, amount, purpose, duration_months }
    """
    body        = request.get_json(silent=True) or {}
    borrower_id = body.get("borrower_id")
    amount      = body.get("amount")
    purpose     = body.get("purpose", "").strip()
    duration    = body.get("duration_months")

    if not all([borrower_id, amount, purpose, duration]):
        return error_response("All fields required: borrower_id, amount, purpose, duration_months.")

    try:
        conn, cursor = get_connection_with_cursor()

        out_loan_id = cursor.var(oracledb.NUMBER)
        cursor.callproc("create_loan_request", [
            int(borrower_id), float(amount), purpose,
            int(duration), out_loan_id
        ])
        conn.commit()

        new_loan_id = int(out_loan_id.getvalue())
        cursor.close()
        conn.close()

        return success_response(
            data={"loan_id": new_loan_id},
            message="Loan request created successfully."
        )

    except oracledb.DatabaseError as e:
        msg = str(e)
        if "20002" in msg: return error_response("Invalid borrower ID.")
        if "20003" in msg: return error_response("KYC not verified. Please complete KYC first.")
        return error_response(clean_oracle_error(e))
    except Exception as e:
        return error_response(str(e), 500)


@api.route("/loans", methods=["GET"])
def get_loans():
    """GET /api/loans?status=pending&risk=low"""
    status = request.args.get("status")
    risk   = request.args.get("risk")

    sql    = """
        SELECT l.loan_id, l.borrower_id, u.name AS borrower_name,
               l.amount, l.funded_amount, l.purpose,
               l.duration_months, l.interest_rate, l.emi_amount,
               l.status, l.risk_level, l.created_at, l.due_date
        FROM loans l
        JOIN users u ON l.borrower_id = u.user_id
        WHERE 1=1
    """
    params = {}

    if status:
        sql   += " AND l.status = :status"
        params["status"] = status
    if risk:
        sql   += " AND l.risk_level = :risk"
        params["risk"] = risk

    sql += " ORDER BY l.created_at DESC"

    try:
        rows = execute_query(sql, params)
        return success_response(data=rows)
    except Exception as e:
        return error_response(str(e), 500)


@api.route("/loan/<int:loan_id>", methods=["GET"])
def get_loan(loan_id):
    try:
        rows = execute_query(
            """
            SELECT l.loan_id, l.borrower_id, u.name AS borrower_name,
                   l.amount, l.funded_amount, l.purpose,
                   l.duration_months, l.interest_rate, l.emi_amount,
                   l.status, l.risk_level, l.created_at, l.funded_at, l.due_date
            FROM loans l
            JOIN users u ON l.borrower_id = u.user_id
            WHERE l.loan_id = :lid
            """,
            {"lid": loan_id}
        )
        if not rows:
            return error_response("Loan not found.", 404)

        loan = rows[0]

        # Get outstanding balance via Oracle function
        try:
            outstanding = call_function("get_outstanding_balance", oracledb.NUMBER, [loan_id])
            loan["outstanding_balance"] = float(outstanding) if outstanding is not None else 0
        except Exception:
            loan["outstanding_balance"] = 0

        return success_response(data=loan)
    except Exception as e:
        return error_response(str(e), 500)


@api.route("/borrower/<int:borrower_id>/loans", methods=["GET"])
def get_borrower_loans(borrower_id):
    try:
        rows = execute_query(
            """
            SELECT loan_id, amount, funded_amount, purpose,
                   duration_months, interest_rate, emi_amount,
                   status, risk_level, created_at, due_date
            FROM loans
            WHERE borrower_id = :bid
            ORDER BY created_at DESC
            """,
            {"bid": borrower_id}
        )
        return success_response(data=rows)
    except Exception as e:
        return error_response(str(e), 500)


# ============================================================
# LENDING ROUTES
# ============================================================

@api.route("/loan/fund", methods=["POST"])
def fund_loan():
    """
    POST /api/loan/fund
    Body: { lender_id, loan_id, amount }
    """
    body      = request.get_json(silent=True) or {}
    lender_id = body.get("lender_id")
    loan_id   = body.get("loan_id")
    amount    = body.get("amount")

    if not all([lender_id, loan_id, amount]):
        return error_response("lender_id, loan_id, and amount are required.")

    try:
        conn, cursor = get_connection_with_cursor()
        cursor.callproc("fund_loan", [int(lender_id), int(loan_id), float(amount)])
        conn.commit()
        cursor.close()
        conn.close()
        return success_response(message=f"Rs.{amount} funded to loan #{loan_id}.")
    except oracledb.DatabaseError as e:
        msg = str(e)
        if "20004" in msg: return error_response("Invalid lender ID.")
        if "20005" in msg: return error_response("Loan is not open for funding.")
        if "20006" in msg: return error_response("Borrowers cannot fund their own loan.")
        if "20007" in msg: return error_response("You have already funded this loan.")
        if "20008" in msg: return error_response("Amount exceeds what is still needed.")
        if "20009" in msg: return error_response("Insufficient wallet balance.")
        return error_response(clean_oracle_error(e))
    except Exception as e:
        return error_response(str(e), 500)


@api.route("/lender/<int:lender_id>/investments", methods=["GET"])
def get_lender_investments(lender_id):
    try:
        rows = execute_query(
            """
            SELECT i.invest_id, i.loan_id, i.amount AS invested_amount,
                   i.invested_at, l.status AS loan_status,
                   l.interest_rate, l.purpose, u.name AS borrower_name,
                   l.risk_level
            FROM investments i
            JOIN loans l ON i.loan_id = l.loan_id
            JOIN users u ON l.borrower_id = u.user_id
            WHERE i.lender_id = :lid
            ORDER BY i.invested_at DESC
            """,
            {"lid": lender_id}
        )
        return success_response(data=rows)
    except Exception as e:
        return error_response(str(e), 500)


# ============================================================
# REPAYMENT ROUTES
# ============================================================

@api.route("/repayment", methods=["POST"])
def make_repayment():
    """
    POST /api/repayment
    Body: { borrower_id, loan_id, amount }
    """
    body        = request.get_json(silent=True) or {}
    borrower_id = body.get("borrower_id")
    loan_id     = body.get("loan_id")
    amount      = body.get("amount")

    if not all([borrower_id, loan_id, amount]):
        return error_response("borrower_id, loan_id, and amount are required.")

    try:
        conn, cursor = get_connection_with_cursor()
        cursor.callproc("make_repayment", [int(borrower_id), int(loan_id), float(amount)])
        conn.commit()
        cursor.close()
        conn.close()
        return success_response(message="Repayment recorded successfully.")
    except oracledb.DatabaseError as e:
        msg = str(e)
        if "20010" in msg: return error_response("No active loan found for this borrower.")
        if "20011" in msg: return error_response("Insufficient wallet balance.")
        if "20012" in msg: return error_response("Insufficient balance (including late penalty).")
        return error_response(clean_oracle_error(e))
    except Exception as e:
        return error_response(str(e), 500)


@api.route("/loan/<int:loan_id>/repayments", methods=["GET"])
def get_repayments(loan_id):
    try:
        rows = execute_query(
            """
            SELECT repay_id, loan_id, borrower_id, amount_paid,
                   payment_date, due_date, is_late, penalty_amount
            FROM repayments
            WHERE loan_id = :lid
            ORDER BY payment_date DESC
            """,
            {"lid": loan_id}
        )
        return success_response(data=rows)
    except Exception as e:
        return error_response(str(e), 500)


# ============================================================
# NOTIFICATION ROUTES
# ============================================================

@api.route("/user/<int:user_id>/notifications", methods=["GET"])
def get_notifications(user_id):
    try:
        rows = execute_query(
            """
            SELECT notif_id, message, is_read, created_at
            FROM notifications
            WHERE user_id = :uid
            ORDER BY created_at DESC
            FETCH FIRST 20 ROWS ONLY
            """,
            {"uid": user_id}
        )
        return success_response(data=rows)
    except Exception as e:
        return error_response(str(e), 500)


@api.route("/user/<int:user_id>/notifications/read", methods=["POST"])
def mark_notifications_read(user_id):
    try:
        execute_query(
            "UPDATE notifications SET is_read = 'Y' WHERE user_id = :uid",
            {"uid": user_id},
            fetch=False
        )
        return success_response(message="All notifications marked as read.")
    except Exception as e:
        return error_response(str(e), 500)


# ============================================================
# TRANSACTION HISTORY
# ============================================================

@api.route("/user/<int:user_id>/transactions", methods=["GET"])
def get_transactions(user_id):
    try:
        rows = execute_query(
            """
            SELECT txn_id, txn_type, amount, description, created_at
            FROM transactions
            WHERE user_id = :uid
            ORDER BY created_at DESC
            FETCH FIRST 50 ROWS ONLY
            """,
            {"uid": user_id}
        )
        return success_response(data=rows)
    except Exception as e:
        return error_response(str(e), 500)


# ============================================================
# ADMIN ANALYTICS
# ============================================================

@api.route("/admin/analytics", methods=["GET"])
def get_analytics():
    try:
        stats = {
            "users": execute_query(
                """
                SELECT role, COUNT(*) AS count, AVG(credit_score) AS avg_credit
                FROM users GROUP BY role
                """
            ),
            "loans": execute_query(
                """
                SELECT status, COUNT(*) AS count, SUM(amount) AS total_amount
                FROM loans GROUP BY status
                """
            ),
            "investments": execute_query(
                """
                SELECT COUNT(*) AS total_investments, SUM(amount) AS total_invested
                FROM investments
                """
            ),
            "repayments": execute_query(
                """
                SELECT COUNT(*) AS total_repayments,
                       SUM(amount_paid) AS total_repaid,
                       SUM(penalty_amount) AS total_penalties
                FROM repayments
                """
            ),
        }
        return success_response(data=stats)
    except Exception as e:
        return error_response(str(e), 500)


# ============================================================
# DEFAULT HANDLING
# ============================================================

@api.route("/loan/<int:loan_id>/default", methods=["POST"])
def mark_defaulted(loan_id):
    try:
        conn, cursor = get_connection_with_cursor()
        cursor.callproc("mark_loan_defaulted", [loan_id])
        conn.commit()
        cursor.close()
        conn.close()
        return success_response(message=f"Loan #{loan_id} marked as defaulted.")
    except oracledb.DatabaseError as e:
        msg = str(e)
        if "20013" in msg: return error_response("Loan is not in an active state.")
        if "20014" in msg: return error_response("Loan is not yet overdue.")
        if "20015" in msg: return error_response("Loan not found.")
        return error_response(clean_oracle_error(e))
    except Exception as e:
        return error_response(str(e), 500)
