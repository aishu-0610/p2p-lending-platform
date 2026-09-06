# ============================================================
# FILE: frontend/streamlit_app.py
# PURPOSE: Complete Streamlit UI for P2P Lending Platform
# Run: streamlit run streamlit_app.py
# ============================================================

import streamlit as st
import requests
import pandas as pd
from datetime import datetime

# ---- Backend API base URL ----
API_BASE = "http://localhost:5001/api"

# ---- Page config ----
st.set_page_config(
    page_title="P2P Lend",
    page_icon="💰",
    layout="wide",
    initial_sidebar_state="expanded"
)

# ---- Custom CSS for a cleaner look ----
st.markdown("""
<style>
    .main-header {
        font-size: 2.2rem;
        font-weight: 700;
        color: #1f4e79;
        margin-bottom: 0.2rem;
    }
    .sub-header {
        color: #666;
        font-size: 1rem;
        margin-bottom: 1.5rem;
    }
    .metric-card {
        background: #f0f4ff;
        border-radius: 10px;
        padding: 1rem;
        border-left: 4px solid #1f4e79;
    }
    .risk-low    { color: #28a745; font-weight: bold; }
    .risk-medium { color: #fd7e14; font-weight: bold; }
    .risk-high   { color: #dc3545; font-weight: bold; }
    .status-pending   { color: #fd7e14; }
    .status-active    { color: #007bff; }
    .status-completed { color: #28a745; }
    .status-defaulted { color: #dc3545; }
</style>
""", unsafe_allow_html=True)


# ============================================================
# API HELPER FUNCTIONS
# ============================================================

def api_post(endpoint, data):
    """Sends a POST request to the backend API"""
    try:
        res = requests.post(f"{API_BASE}{endpoint}", json=data, timeout=10)
        return res.json()
    except requests.exceptions.ConnectionError:
        return {"success": False, "error": "Cannot connect to backend. Is Flask running?"}
    except Exception as e:
        return {"success": False, "error": str(e)}


def api_get(endpoint, params=None):
    """Sends a GET request to the backend API"""
    try:
        res = requests.get(f"{API_BASE}{endpoint}", params=params, timeout=10)
        return res.json()
    except requests.exceptions.ConnectionError:
        return {"success": False, "error": "Cannot connect to backend. Is Flask running?"}
    except Exception as e:
        return {"success": False, "error": str(e)}


def show_error(msg):
    st.error(f"❌ {msg}")


def show_success(msg):
    st.success(f"✅ {msg}")


def format_currency(amount):
    """Format number as Indian rupees"""
    if amount is None:
        return "Rs. 0"
    return f"Rs. {float(amount):,.2f}"


def format_date(date_str):
    """Format Oracle date string nicely"""
    if not date_str:
        return "N/A"
    try:
        return str(date_str)[:10]
    except:
        return str(date_str)


def get_risk_badge(risk):
    colors = {"low": "🟢", "medium": "🟡", "high": "🔴"}
    return colors.get(risk, "⚪") + " " + str(risk).upper()


def get_status_badge(status):
    icons = {
        "pending":   "🕐",
        "active":    "🔵",
        "funded":    "💰",
        "completed": "✅",
        "defaulted": "❌"
    }
    return icons.get(status, "❓") + " " + str(status).capitalize()


# ============================================================
# SESSION STATE INITIALIZATION
# ============================================================

if "logged_in" not in st.session_state:
    st.session_state.logged_in  = False
    st.session_state.user       = None
    st.session_state.user_id    = None
    st.session_state.user_role  = None
    st.session_state.user_name  = ""

# Restore login after refresh using query params
query = st.query_params
if "uid" in query and not st.session_state.logged_in:
    uid = query["uid"]
    res = api_get(f"/user/{uid}")
    if res.get("success"):
        user = res["data"]
        st.session_state.logged_in = True
        st.session_state.user = user
        st.session_state.user_id = user["user_id"]
        st.session_state.user_role = user["role"]
        st.session_state.user_name = user["name"]


# ============================================================
# HOME PAGE (Login / Register)
# ============================================================

def show_home_page():
    st.markdown('<div class="main-header">💰 P2P Lend</div>', unsafe_allow_html=True)
    st.markdown('<div class="sub-header">Connect Borrowers & Lenders — Directly</div>', unsafe_allow_html=True)

    col1, col2, col3 = st.columns([1, 2, 1])
    with col2:
        tab_login, tab_register = st.tabs(["🔐 Login", "📝 Register"])

        # ---- LOGIN TAB ----
        with tab_login:
            st.subheader("Login to your account")
            email    = st.text_input("Email", key="login_email", placeholder="you@example.com")
            password = st.text_input("Password", type="password", key="login_password")

            if st.button("Login", use_container_width=True, type="primary"):
                if not email or not password:
                    show_error("Please enter email and password.")
                else:
                    res = api_post("/login", {"email": email, "password": password})
                    if res.get("success"):
                        user = res["data"]
                        st.session_state.logged_in = True
                        st.session_state.user      = user
                        st.session_state.user_id   = user["user_id"]
                        st.session_state.user_role = user["role"]
                        st.session_state.user_name = user["name"]

                        # keep login after refresh
                        st.query_params["uid"] = user["user_id"]

                        show_success(f"Welcome back, {user['name']}!")
                        st.rerun()
                    else:
                        show_error(res.get("error", "Login failed."))

        # ---- REGISTER TAB ----
        with tab_register:
            st.subheader("Create an account")
            reg_name     = st.text_input("Full Name", key="reg_name", placeholder="John Doe")
            reg_email    = st.text_input("Email", key="reg_email", placeholder="you@example.com")
            reg_password = st.text_input("Password", type="password", key="reg_password")
            reg_role     = st.selectbox("I am a", ["borrower", "lender"], key="reg_role")

            st.info("ℹ️ After registering, you'll need KYC verification to request loans.")

            if st.button("Register", use_container_width=True, type="primary"):
                if not all([reg_name, reg_email, reg_password]):
                    show_error("All fields are required.")
                else:
                    res = api_post("/register", {
                        "name": reg_name,
                        "email": reg_email,
                        "password": reg_password,
                        "role": reg_role
                    })
                    if res.get("success"):
                        show_success("Account created! Please login.")
                    else:
                        show_error(res.get("error", "Registration failed."))


# ============================================================
# BORROWER DASHBOARD
# ============================================================

def show_borrower_dashboard():
    user    = st.session_state.user
    user_id = st.session_state.user_id

    st.markdown(f'<div class="main-header">👤 Borrower Dashboard</div>', unsafe_allow_html=True)
    st.markdown(f'<div class="sub-header">Hello, {user["name"]} | Credit Score: {int(float(user.get("credit_score", 600)))}</div>',
                unsafe_allow_html=True)

    # ---- Quick stats row ----
    col1, col2, col3, col4 = st.columns(4)
    col1.metric("💰 Wallet", format_currency(user.get("wallet_balance", 0)))
    col2.metric("📊 Credit Score", int(float(user.get("credit_score", 600))))
    col3.metric("🔍 KYC Status", user.get("kyc_status", "pending").capitalize())

    # Count active loans
    loans_res = api_get(f"/borrower/{user_id}/loans")
    my_loans  = loans_res.get("data", []) if loans_res.get("success") else []
    active_count = sum(1 for l in my_loans if l.get("status") in ("active", "funded"))
    col4.metric("📋 Active Loans", active_count)

    st.divider()

    # ---- Tabs for different actions ----
    tab1, tab2, tab3, tab4, tab5 = st.tabs([
        "➕ Request Loan",
        "📋 My Loans",
        "💳 Make Repayment",
        "🧾 Repayment History",
        "💵 Deposit"
    ])

    # ---- TAB 1: Request a new loan ----
    with tab1:
        st.subheader("Request a New Loan")

        if user.get("kyc_status") != "verified":
            st.warning("⚠️ Your KYC is not verified yet. Please wait for admin approval before requesting a loan.")
        else:
            with st.form("loan_request_form"):
                amount   = st.number_input("Loan Amount (Rs.)", min_value=1000, max_value=2000000, value=50000, step=1000)
                purpose  = st.text_area("Purpose of Loan", placeholder="Describe why you need this loan...")
                duration = st.slider("Duration (months)", min_value=1, max_value=60, value=12)

                st.info("💡 Interest rate and EMI will be calculated automatically based on your credit score.")

                submitted = st.form_submit_button("Submit Loan Request", type="primary")

                if submitted:
                    if not purpose.strip():
                        show_error("Please describe the purpose of the loan.")
                    else:
                        res = api_post("/loan/create", {
                            "borrower_id":     user_id,
                            "amount":          amount,
                            "purpose":         purpose,
                            "duration_months": duration
                        })
                        if res.get("success"):
                            show_success(f"Loan request submitted! Loan ID: {res['data']['loan_id']}")
                            st.rerun()
                        else:
                            show_error(res.get("error", "Failed to create loan."))

    # ---- TAB 2: View my loans ----
    with tab2:
        st.subheader("My Loan Requests")

        if not my_loans:
            st.info("You haven't requested any loans yet.")
        else:
            for loan in my_loans:
                with st.expander(
                    f"Loan #{loan['loan_id']} — {format_currency(loan['amount'])} "
                    f"| {get_status_badge(loan.get('status', ''))} "
                    f"| {get_risk_badge(loan.get('risk_level', 'high'))}"
                ):
                    c1, c2, c3 = st.columns(3)
                    c1.write(f"**Amount:** {format_currency(loan['amount'])}")
                    c1.write(f"**Funded:** {format_currency(loan.get('funded_amount', 0))}")
                    c2.write(f"**Interest Rate:** {loan.get('interest_rate', 'N/A')}% p.a.")
                    c2.write(f"**EMI:** {format_currency(loan.get('emi_amount', 0))}")
                    c3.write(f"**Duration:** {loan.get('duration_months')} months")
                    c3.write(f"**Due Date:** {format_date(loan.get('due_date'))}")
                    st.write(f"**Purpose:** {loan.get('purpose', '')}")

                    # Show funding progress bar
                    funded = float(loan.get("funded_amount", 0) or 0)
                    total  = float(loan.get("amount", 1) or 1)
                    st.progress(min(funded / total, 1.0), text=f"Funding: {format_currency(funded)} / {format_currency(total)}")

    # ---- TAB 3: Make a repayment ----
    with tab3:
        st.subheader("Make a Repayment")

        # Only show active/funded loans
        active_loans = [l for l in my_loans if l.get("status") in ("active", "funded")]

        if not active_loans:
            st.info("No active loans to repay right now.")
        else:
            with st.form("repayment_form"):
                loan_options = {
                    f"Loan #{l['loan_id']} — {format_currency(l['amount'])} ({l['status']})": l["loan_id"]
                    for l in active_loans
                }
                selected_loan = st.selectbox("Select Loan", list(loan_options.keys()))
                selected_loan_id = loan_options[selected_loan]

                # Show outstanding balance
                loan_detail = api_get(f"/loan/{selected_loan_id}")
                if loan_detail.get("success"):
                    outstanding = loan_detail["data"].get("outstanding_balance", 0)
                    emi         = loan_detail["data"].get("emi_amount", 0)
                    st.info(f"📌 Outstanding Balance: {format_currency(outstanding)} | EMI Amount: {format_currency(emi)}")

                amount = st.number_input("Repayment Amount (Rs.)", min_value=100.0, value=float(emi or 1000), step=100.0)

                pay_btn = st.form_submit_button("Make Payment", type="primary")
                if pay_btn:
                    res = api_post("/repayment", {
                        "borrower_id": user_id,
                        "loan_id":     selected_loan_id,
                        "amount":      amount
                    })
                    if res.get("success"):
                        show_success("Repayment recorded successfully!")
                        st.rerun()
                    else:
                        show_error(res.get("error", "Repayment failed."))

    # ---- TAB 4: Repayment history ----
    with tab4:
        st.subheader("Repayment History")
        if not my_loans:
            st.info("No loans yet.")
        else:
            loan_ids = [l["loan_id"] for l in my_loans]
            all_repayments = []
            for lid in loan_ids:
                res = api_get(f"/loan/{lid}/repayments")
                if res.get("success"):
                    all_repayments.extend(res.get("data", []))

            if not all_repayments:
                st.info("No repayments made yet.")
            else:
                df = pd.DataFrame(all_repayments)
                df["is_late"]       = df["is_late"].map({"Y": "⚠️ Late", "N": "✅ On Time"})
                df["amount_paid"]   = df["amount_paid"].apply(lambda x: f"Rs.{float(x):,.2f}")
                df["penalty_amount"]= df["penalty_amount"].apply(lambda x: f"Rs.{float(x):,.2f}")
                st.dataframe(df[["loan_id", "amount_paid", "penalty_amount", "is_late", "payment_date"]])

    # ---- TAB 5: Deposit to wallet ----
    with tab5:
        st.subheader("Deposit to Wallet")
        st.write(f"**Current Balance:** {format_currency(user.get('wallet_balance', 0))}")

        with st.form("deposit_form_b"):
            dep_amount = st.number_input("Amount to Deposit (Rs.)", min_value=100, max_value=1000000, value=10000, step=500)
            if st.form_submit_button("Deposit", type="primary"):
                res = api_post(f"/user/{user_id}/deposit", {"amount": dep_amount})
                if res.get("success"):
                    show_success(f"Rs.{dep_amount} deposited!")
                    # Refresh user data
                    user_res = api_get(f"/user/{user_id}")
                    if user_res.get("success"):
                        st.session_state.user = user_res["data"]
                    st.rerun()
                else:
                    show_error(res.get("error", "Deposit failed."))


# ============================================================
# LENDER DASHBOARD
# ============================================================

def show_lender_dashboard():
    user    = st.session_state.user
    user_id = st.session_state.user_id

    st.markdown(f'<div class="main-header">🏦 Lender Dashboard</div>', unsafe_allow_html=True)
    st.markdown(f'<div class="sub-header">Hello, {user["name"]} — Start earning by lending!</div>',
                unsafe_allow_html=True)

    # Quick stats
    col1, col2 = st.columns(2)
    col1.metric("💰 Wallet Balance", format_currency(user.get("wallet_balance", 0)))

    invest_res   = api_get(f"/lender/{user_id}/investments")
    investments  = invest_res.get("data", []) if invest_res.get("success") else []
    total_invested = sum(float(i.get("invested_amount", 0) or 0) for i in investments)
    col2.metric("📊 Total Invested", format_currency(total_invested))

    st.divider()

    tab1, tab2, tab3 = st.tabs([
        "🔍 Browse Loans",
        "💸 Fund a Loan",
        "📈 My Investments"
    ])

    # ---- TAB 1: Browse pending loans ----
    with tab1:
        st.subheader("Available Loan Requests")

        # Filter controls
        cf1, cf2 = st.columns(2)
        filter_risk = cf1.selectbox("Filter by Risk", ["All", "low", "medium", "high"])
        filter_min_rate = cf2.number_input("Min Interest Rate (%)", min_value=0.0, max_value=30.0, value=0.0, step=0.5)

        params = {"status": "pending"}
        if filter_risk != "All":
            params["risk"] = filter_risk

        loans_res = api_get("/loans", params=params)
        loans     = loans_res.get("data", []) if loans_res.get("success") else []

        # Filter by interest rate client-side
        if filter_min_rate > 0:
            loans = [l for l in loans if float(l.get("interest_rate", 0) or 0) >= filter_min_rate]

        if not loans:
            st.info("No pending loans found with selected filters.")
        else:
            for loan in loans:
                remaining = float(loan["amount"] or 0) - float(loan.get("funded_amount", 0) or 0)
                with st.expander(
                    f"Loan #{loan['loan_id']} — {format_currency(loan['amount'])} "
                    f"| {get_risk_badge(loan.get('risk_level', ''))} "
                    f"| Rate: {loan.get('interest_rate', 'N/A')}%"
                ):
                    c1, c2 = st.columns(2)
                    c1.write(f"**Borrower:** {loan.get('borrower_name', 'N/A')}")
                    c1.write(f"**Amount:** {format_currency(loan['amount'])}")
                    c1.write(f"**Remaining Needed:** {format_currency(remaining)}")
                    c2.write(f"**Interest Rate:** {loan.get('interest_rate')}% p.a.")
                    c2.write(f"**Duration:** {loan.get('duration_months')} months")
                    c2.write(f"**Risk Level:** {get_risk_badge(loan.get('risk_level', ''))}")
                    st.write(f"**Purpose:** {loan.get('purpose', '')}")

                    funded = float(loan.get("funded_amount", 0) or 0)
                    total  = float(loan.get("amount", 1) or 1)
                    st.progress(min(funded / total, 1.0), text=f"Funded: {format_currency(funded)} / {format_currency(total)}")

    # ---- TAB 2: Fund a specific loan ----
    with tab2:
        st.subheader("Fund a Loan")

        with st.form("fund_loan_form"):
            loan_id_input = st.number_input("Enter Loan ID to Fund", min_value=1, step=1)

            # Show loan details if ID entered
            if loan_id_input:
                loan_detail_res = api_get(f"/loan/{int(loan_id_input)}")
                if loan_detail_res.get("success"):
                    ld = loan_detail_res["data"]
                    remaining = float(ld["amount"]) - float(ld.get("funded_amount", 0) or 0)
                    st.info(
                        f"**Loan #{ld['loan_id']}** | {format_currency(ld['amount'])} "
                        f"| {get_risk_badge(ld.get('risk_level', ''))} "
                        f"| Remaining: {format_currency(remaining)} "
                        f"| Rate: {ld.get('interest_rate')}%"
                    )

            fund_amount = st.number_input("Amount to Fund (Rs.)", min_value=100, value=5000, step=500)

            fund_btn = st.form_submit_button("Fund This Loan", type="primary")
            if fund_btn:
                res = api_post("/loan/fund", {
                    "lender_id": user_id,
                    "loan_id":   int(loan_id_input),
                    "amount":    fund_amount
                })
                if res.get("success"):
                    show_success(res["message"])

                    # refresh wallet after funding
                    user_res = api_get(f"/user/{user_id}")
                    if user_res.get("success"):
                        st.session_state.user = user_res["data"]

                    st.rerun()
                else:
                    show_error(res.get("error", "Funding failed."))

    # ---- TAB 3: My investments ----
    with tab3:
        st.subheader("My Investment Portfolio")

        if not investments:
            st.info("You haven't funded any loans yet.")
        else:
            for inv in investments:
                status = inv.get("loan_status", "")
                with st.expander(
                    f"Loan #{inv['loan_id']} — Invested {format_currency(inv['invested_amount'])} "
                    f"| {get_status_badge(status)}"
                ):
                    c1, c2 = st.columns(2)
                    c1.write(f"**Borrower:** {inv.get('borrower_name', 'N/A')}")
                    c1.write(f"**Invested:** {format_currency(inv['invested_amount'])}")
                    c1.write(f"**Purpose:** {inv.get('purpose', '')}")
                    c2.write(f"**Interest Rate:** {inv.get('interest_rate', 'N/A')}%")
                    c2.write(f"**Risk Level:** {get_risk_badge(inv.get('risk_level', ''))}")
                    c2.write(f"**Status:** {get_status_badge(status)}")

        # Deposit funds
        st.divider()
        st.subheader("Deposit Funds to Wallet")
        with st.form("deposit_form_l"):
            dep_amount = st.number_input("Deposit Amount (Rs.)", min_value=100, max_value=5000000, value=50000, step=1000)
            if st.form_submit_button("Deposit", type="primary"):
                res = api_post(f"/user/{user_id}/deposit", {"amount": dep_amount})
                if res.get("success"):
                    show_success(f"Rs.{dep_amount} added to wallet!")
                    user_res = api_get(f"/user/{user_id}")
                    if user_res.get("success"):
                        st.session_state.user = user_res["data"]
                    st.rerun()
                else:
                    show_error(res.get("error", "Deposit failed."))


# ============================================================
# ADMIN DASHBOARD
# ============================================================

def show_admin_dashboard():
    user_id = st.session_state.user_id

    st.markdown('<div class="main-header">🛡️ Admin Dashboard</div>', unsafe_allow_html=True)
    st.markdown('<div class="sub-header">Platform management and oversight</div>', unsafe_allow_html=True)

    tab1, tab2, tab3, tab4 = st.tabs([
        "📊 Analytics",
        "👥 Manage Users",
        "📋 All Loans",
        "⚠️ Handle Defaults"
    ])

    # ---- TAB 1: Analytics ----
    with tab1:
        st.subheader("Platform Analytics")

        analytics_res = api_get("/admin/analytics")
        if analytics_res.get("success"):
            data = analytics_res["data"]

            # User stats
            st.markdown("#### Users by Role")
            if data.get("users"):
                df_users = pd.DataFrame(data["users"])
                st.dataframe(df_users, use_container_width=True)

            # Loan stats
            st.markdown("#### Loans by Status")
            if data.get("loans"):
                df_loans = pd.DataFrame(data["loans"])
                st.dataframe(df_loans, use_container_width=True)

            # Investment and repayment summaries
            c1, c2 = st.columns(2)
            with c1:
                st.markdown("#### Investments")
                if data.get("investments") and data["investments"]:
                    inv_data = data["investments"][0]
                    st.metric("Total Investments", inv_data.get("total_investments", 0))
                    st.metric("Total Amount Invested", format_currency(inv_data.get("total_invested", 0)))

            with c2:
                st.markdown("#### Repayments")
                if data.get("repayments") and data["repayments"]:
                    rep_data = data["repayments"][0]
                    st.metric("Total Repayments", rep_data.get("total_repayments", 0))
                    st.metric("Total Repaid", format_currency(rep_data.get("total_repaid", 0)))
                    st.metric("Total Penalties", format_currency(rep_data.get("total_penalties", 0)))
        else:
            show_error("Could not load analytics.")

    # ---- TAB 2: Manage users ----
    with tab2:
        st.subheader("All Registered Users")

        users_res = api_get("/users")
        if users_res.get("success"):
            users_list = users_res.get("data", [])

            if users_list:
                df = pd.DataFrame(users_list)
                st.dataframe(
                    df[["user_id", "name", "email", "role", "credit_score", "wallet_balance", "kyc_status"]],
                    use_container_width=True
                )

                st.divider()
                st.subheader("Update KYC Status")

                with st.form("kyc_form"):
                    target_user_id = st.number_input("User ID", min_value=1, step=1)
                    kyc_status     = st.selectbox("New KYC Status", ["verified", "rejected"])

                    if st.form_submit_button("Update KYC", type="primary"):
                        res = api_post(f"/user/{int(target_user_id)}/kyc", {
                            "admin_id": user_id,
                            "status":   kyc_status
                        })
                        if res.get("success"):
                            show_success(f"KYC updated to {kyc_status}.")
                        else:
                            show_error(res.get("error", "Update failed."))
        else:
            show_error("Could not load users.")

    # ---- TAB 3: All loans ----
    with tab3:
        st.subheader("All Platform Loans")

        status_filter = st.selectbox("Filter by Status",
            ["All", "pending", "active", "funded", "completed", "defaulted"])

        params = {}
        if status_filter != "All":
            params["status"] = status_filter

        loans_res = api_get("/loans", params=params)
        if loans_res.get("success"):
            loans = loans_res.get("data", [])
            if loans:
                df = pd.DataFrame(loans)
                cols = ["loan_id", "borrower_name", "amount", "funded_amount",
                        "interest_rate", "status", "risk_level", "created_at"]
                st.dataframe(df[cols], use_container_width=True)
            else:
                st.info("No loans found.")
        else:
            show_error("Could not load loans.")

    # ---- TAB 4: Handle defaults ----
    with tab4:
        st.subheader("Mark Overdue Loans as Defaulted")

        st.warning("⚠️ Use this carefully. This action reduces borrower credit score and notifies all lenders.")

        with st.form("default_form"):
            loan_id_def = st.number_input("Loan ID to Default", min_value=1, step=1)

            if st.form_submit_button("Mark as Defaulted", type="primary"):
                res = api_post(f"/loan/{int(loan_id_def)}/default", {})
                if res.get("success"):
                    show_success(f"Loan #{loan_id_def} marked as defaulted.")
                else:
                    show_error(res.get("error", "Could not default loan."))


# ============================================================
# SIDEBAR: Navigation and Notifications
# ============================================================

def show_sidebar():
    with st.sidebar:
        st.markdown("## 💰 P2P Lend")
        st.divider()

        if st.session_state.logged_in:
            user    = st.session_state.user
            user_id = st.session_state.user_id

            # User info card
            st.markdown(f"**👤 {user.get('name', 'User')}**")
            st.caption(f"Role: {user.get('role', '').capitalize()}")
            st.caption(f"Wallet: {format_currency(user.get('wallet_balance', 0))}")

            # Credit score for borrowers
            if user.get("role") == "borrower":
                score = int(float(user.get("credit_score", 600)))
                color = "green" if score >= 700 else ("orange" if score >= 580 else "red")
                st.markdown(f"Credit Score: **:{color}[{score}]**")

            st.divider()

            # Notifications
            notif_res = api_get(f"/user/{user_id}/notifications")
            if notif_res.get("success"):
                notifs = notif_res.get("data", [])
                unread = [n for n in notifs if n.get("is_read") == "N"]

                if unread:
                    st.markdown(f"**🔔 Notifications ({len(unread)} new)**")
                    for n in unread[:3]:  # Show max 3
                        st.info(n.get("message", ""))
                    if st.button("Mark all as read"):
                        api_post(f"/user/{user_id}/notifications/read", {})
                        st.rerun()
                else:
                    st.caption("🔔 No new notifications")

            st.divider()

            if st.button("🚪 Logout", use_container_width=True):
                st.session_state.logged_in = False
                st.session_state.user      = None
                st.session_state.user_id   = None
                st.session_state.user_role = None
                st.rerun()
        else:
            st.info("Please login to access the platform.")


# ============================================================
# MAIN APP ROUTER
# ============================================================

def main():
    show_sidebar()

    if not st.session_state.logged_in:
        show_home_page()
    else:
        role = st.session_state.user_role

        if role == "borrower":
            show_borrower_dashboard()
        elif role == "lender":
            show_lender_dashboard()
        elif role == "admin":
            show_admin_dashboard()
        else:
            st.error("Unknown user role. Please contact support.")


# Entry point
if __name__ == "__main__":
    main()
