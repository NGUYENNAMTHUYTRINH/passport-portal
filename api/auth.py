"""
Authentication API endpoints - Oracle version
"""
from flask import Blueprint, request, jsonify
from database.db import execute_query
from utils.auth_utils import generate_jwt
from utils.audit_utils import log_action
import bcrypt

auth_bp = Blueprint('auth', __name__, url_prefix='/api/auth')


@auth_bp.route('/login', methods=['POST'])
def login():
    """Login with bcrypt password check"""
    data = request.get_json()
    
    if not data or not data.get('username') or not data.get('password'):
        return jsonify({'error': 'Username and password required'}), 400
    
    username = data['username']
    password = data['password']
    
    # Query user (Oracle - uses password_hash column)
    query = """
        SELECT u.user_id, u.username, u.password_hash, r.name as role
        FROM USERS u
        JOIN ROLES r ON u.role_id = r.role_id
        WHERE u.username = ?
    """
    
    try:
        rows = execute_query(query, (username,), fetch=True)
    except Exception as e:
        print(f"Login query error: {e}")
        # Check for working hours violation
        if "WORKING_HOURS_VIOLATION" in str(e):
            return jsonify({'error': 'Truy cập tài khoản chỉ được phép trong giờ làm việc (07:00 - 22:00)', 'error_code': 'WORKING_HOURS_VIOLATION'}), 403
        return jsonify({'error': 'Database error'}), 500
    
    if not rows:
        return jsonify({'error': 'Invalid username or password'}), 401
    
    user_row = rows[0]
    user_id = user_row['user_id']
    stored_username = user_row['username']
    stored_password_hash = user_row['password_hash']
    role = user_row['role']
    
    # Bcrypt password verification
    try:
        if not bcrypt.checkpw(password.encode('utf-8'), stored_password_hash.encode('utf-8')):
            return jsonify({'error': 'Invalid username or password'}), 401
    except Exception as e:
        # Fallback to plain text comparison (for testing)
        if password != stored_password_hash:
            return jsonify({'error': 'Invalid username or password'}), 401
    
    # Generate JWT with database credentials
    # Map application users to database users
    db_username_map = {
        'xt_user': 'XT_USER',
        'xd_user': 'XD_USER',
        'lt_user': 'LT_USER',
        'gs_user': 'GS_USER'
    }
    
    db_username = db_username_map.get(stored_username.lower(), stored_username.upper() + '_USER')
    db_password = db_username  # Oracle database users have password = username
    
    token = generate_jwt(user_id, role, stored_username, db_username, db_password)
    
    # Log action
    log_action(user_id, 'LOGIN', f'User {stored_username} logged in')
    
    return jsonify({
        'token': token,
        'user': {
            'user_id': user_id,
            'username': stored_username,
            'role': role
        }
    }), 200


@auth_bp.route('/logout', methods=['POST'])
def logout():
    """Logout"""
    return jsonify({'message': 'Logged out successfully'}), 200