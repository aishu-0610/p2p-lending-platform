# ============================================================
# FILE: backend/db_connection.py
# PURPOSE: Oracle database connection helper
# FIXED: JSON-safe type conversion for Oracle data types
# ============================================================

import oracledb
import os
import decimal
import datetime

# ---- Oracle DB Config ----
# Reads from environment variables, falling back to local dev defaults.
# Set these in a .env file (not committed) or your shell before running.
DB_CONFIG = {
    "user": os.environ.get("DB_USER", "system"),
    "password": os.environ.get("DB_PASSWORD", "oracle"),
    "dsn": os.environ.get("DB_DSN", "localhost:1521/FREEPDB1")
}


def convert_value(val):
    """
    Converts Oracle-specific types to plain Python types
    so Flask can serialize them to JSON without crashing.

    Oracle returns:
      - Numbers  as decimal.Decimal  -> convert to float
      - Dates    as datetime objects -> convert to string
      - LOB      objects             -> read() to string
    """
    if val is None:
        return None
    if isinstance(val, decimal.Decimal):
        return float(val)
    if isinstance(val, (datetime.datetime, datetime.date)):
        return str(val)
    if hasattr(val, 'read'):   # Oracle LOB (CLOB/BLOB)
        return val.read()
    return val


def row_to_dict(cursor, row):
    """Converts a single Oracle row to a clean JSON-safe Python dict."""
    columns = [col[0].lower() for col in cursor.description]
    return {col: convert_value(val) for col, val in zip(columns, row)}


def get_connection():
    """
    Returns an Oracle DB connection.
    Uses thin mode by default (no Oracle Instant Client needed).
    """
    try:
        conn = oracledb.connect(
            user=DB_CONFIG["user"],
            password=DB_CONFIG["password"],
            dsn=DB_CONFIG["dsn"]
        )
        return conn
    except oracledb.DatabaseError as e:
        print(f"[DB ERROR] Could not connect to Oracle: {e}")
        raise


def execute_query(sql, params=None, fetch=True):
    """
    Runs a SQL query and returns rows as a list of JSON-safe dicts.
    If fetch=False, commits and returns rowcount.
    """
    conn = get_connection()
    try:
        cursor = conn.cursor()
        cursor.execute(sql, params or {})

        if fetch:
            rows = cursor.fetchall()
            return [row_to_dict(cursor, row) for row in rows]
        else:
            conn.commit()
            return cursor.rowcount

    except oracledb.DatabaseError as e:
        conn.rollback()
        raise
    finally:
        cursor.close()
        conn.close()


def get_connection_with_cursor():
    """
    Returns (conn, cursor) for use with stored procedures that have OUT params.
    Caller must call conn.commit(), cursor.close(), conn.close() after use.
    """
    conn = get_connection()
    cursor = conn.cursor()
    return conn, cursor


def call_function(func_name, return_type, params):
    """
    Calls an Oracle function and returns its converted return value.
    return_type: e.g. oracledb.NUMBER or oracledb.STRING
    """
    conn = get_connection()
    try:
        cursor = conn.cursor()
        result = cursor.callfunc(func_name, return_type, params)
        return convert_value(result)
    except oracledb.DatabaseError as e:
        raise
    finally:
        cursor.close()
        conn.close()
