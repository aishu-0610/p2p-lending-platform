# ============================================================
# FILE: backend/app.py
# ============================================================

from flask import Flask, jsonify
from flask_cors import CORS
from api_routes import api

app = Flask(__name__)
CORS(app)

app.register_blueprint(api, url_prefix="/api")

@app.errorhandler(404)
def not_found(e):
    return jsonify({"success": False, "error": "Endpoint not found."}), 404

@app.errorhandler(405)
def method_not_allowed(e):
    return jsonify({"success": False, "error": "Method not allowed."}), 405

@app.errorhandler(500)
def server_error(e):
    return jsonify({"success": False, "error": f"Internal server error: {str(e)}"}), 500

@app.errorhandler(Exception)
def handle_exception(e):
    return jsonify({"success": False, "error": str(e)}), 500

@app.route("/")
def index():
    return jsonify({"status": "P2P Lending API is running", "version": "1.0"})

if __name__ == "__main__":
    print("=" * 50)
    print("  P2P Lending Backend starting...")
    print("  API base URL: http://localhost:5001/api")
    print("  Health check: http://localhost:5001/")
    print("=" * 50)
    app.run(debug=True, host="0.0.0.0", port=5001)
