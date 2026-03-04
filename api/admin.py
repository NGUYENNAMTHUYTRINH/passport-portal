"""
Admin API endpoints - Manage all resources
Accessible only with valid passport account credentials
"""
from flask import Blueprint, request, jsonify
from database.db import execute_query
from utils.auth_utils import generate_jwt
from utils.audit_utils import log_action
import bcrypt
import os
from dotenv import load_dotenv

load_dotenv()

admin_bp = Blueprint('admin', __name__, url_prefix='/api/admin')

# Get admin credentials from environment variables
ADMIN_USERNAME = os.getenv('ADMIN_USERNAME', 'passport')
ADMIN_PASSWORD_PLAIN = os.getenv('ADMIN_PASSWORD', 'password123')

# Hash the password for comparison (bcrypt)
try:
    ADMIN_PASSWORD_HASH = bcrypt.hashpw(
        ADMIN_PASSWORD_PLAIN.encode('utf-8'), 
        bcrypt.gensalt()
    ).decode('utf-8')
except:
    # Fallback if bcrypt fails
    ADMIN_PASSWORD_HASH = ADMIN_PASSWORD_PLAIN


def verify_admin(token):
    """Verify if request contains valid admin token"""
    auth_header = request.headers.get('Authorization')
    if not auth_header or not auth_header.startswith('Bearer '):
        return False, None
    
    from utils.auth_utils import verify_jwt
    token = auth_header.replace('Bearer ', '')
    payload = verify_jwt(token)
    
    if not payload:
        return False, None
    
    # Check if user is admin
    return payload.get('role') == 'ADMIN', payload


@admin_bp.route('/authenticate', methods=['POST'])
def admin_login():
    """Authenticate admin with passport account"""
    data = request.get_json()
    
    if not data or not data.get('username') or not data.get('password'):
        return jsonify({'error': 'Username and password required'}), 400
    
    username = data['username']
    password = data['password']
    
    # Check admin credentials
    if username != ADMIN_USERNAME:
        return jsonify({'error': 'Invalid credentials'}), 401
    
    # Compare password (plain text comparison for simplicity)
    if password != ADMIN_PASSWORD_PLAIN:
        return jsonify({'error': 'Invalid credentials'}), 401
    
    # Generate admin token
    token = generate_jwt(0, 'ADMIN', ADMIN_USERNAME, 'SYS', 'sysdba')
    
    return jsonify({
        'token': token,
        'user': {
            'username': ADMIN_USERNAME,
            'role': 'ADMIN'
        }
    }), 200


@admin_bp.route('/users', methods=['GET'])
def get_all_users():
    """Get all users in system"""
    is_admin, _ = verify_admin(request.headers.get('Authorization'))
    if not is_admin:
        return jsonify({'error': 'Unauthorized'}), 403
    
    query = """
        SELECT u.user_id, u.username, r.name as role, u.created_at
        FROM USERS u
        JOIN ROLES r ON u.role_id = r.role_id
        ORDER BY u.created_at DESC
    """
    
    try:
        rows = execute_query(query, fetch=True)
        users = []
        for row in rows:
            users.append({
                'user_id': row['user_id'],
                'username': row['username'],
                'role': row['role'],
                'created_at': row['created_at'].strftime('%Y-%m-%d %H:%M:%S') if row['created_at'] else None
            })
        return jsonify({'users': users}), 200
    except Exception as e:
        return jsonify({'error': str(e)}), 500


@admin_bp.route('/users/<int:user_id>', methods=['DELETE'])
def delete_user(user_id):
    """Delete user account - DISABLED for system users"""
    is_admin, _ = verify_admin(request.headers.get('Authorization'))
    if not is_admin:
        return jsonify({'error': 'Unauthorized'}), 403
    
    return jsonify({'error': 'Cannot delete system users'}), 403


@admin_bp.route('/residents', methods=['GET'])
def get_all_residents():
    """Get all residents"""
    is_admin, _ = verify_admin(request.headers.get('Authorization'))
    if not is_admin:
        return jsonify({'error': 'Unauthorized'}), 403
    
    query = "SELECT id_number, full_name, address, gender, birth_date FROM RESIDENTDATA ORDER BY full_name"
    
    try:
        rows = execute_query(query, fetch=True)
        residents = []
        for row in rows:
            residents.append({
                'id_number': row['id_number'],
                'full_name': row['full_name'],
                'address': row['address'],
                'gender': row['gender'],
                'birth_date': row['birth_date'].strftime('%Y-%m-%d') if row['birth_date'] else None
            })
        return jsonify({'residents': residents, 'total': len(residents)}), 200
    except Exception as e:
        return jsonify({'error': str(e)}), 500


@admin_bp.route('/residents/search', methods=['GET'])
def search_residents():
    """Search residents by name or ID"""
    is_admin, _ = verify_admin(request.headers.get('Authorization'))
    if not is_admin:
        return jsonify({'error': 'Unauthorized'}), 403
    
    search_term = request.args.get('q', '').strip()
    if not search_term or len(search_term) < 2:
        return jsonify({'residents': []}), 200
    
    query = """
        SELECT id_number, full_name, address, gender, birth_date
        FROM RESIDENTDATA
        WHERE UPPER(full_name) LIKE UPPER(?) OR id_number LIKE ?
        ORDER BY full_name
        FETCH FIRST 10 ROWS ONLY
    """
    
    try:
        search_pattern = f'%{search_term}%'
        rows = execute_query(query, (search_pattern, search_pattern), fetch=True)
        residents = []
        for row in rows:
            residents.append({
                'id_number': row['id_number'],
                'full_name': row['full_name'],
                'address': row['address'],
                'gender': row['gender'],
                'birth_date': row['birth_date'].strftime('%Y-%m-%d') if row['birth_date'] else None
            })
        return jsonify({'residents': residents}), 200
    except Exception as e:
        return jsonify({'error': str(e)}), 500


@admin_bp.route('/residents', methods=['POST'])
def add_resident():
    """Add new resident to database"""
    is_admin, _ = verify_admin(request.headers.get('Authorization'))
    if not is_admin:
        return jsonify({'error': 'Unauthorized'}), 403
    
    data = request.get_json()
    
    # Validate required fields
    required_fields = ['id_number', 'full_name', 'address', 'gender']
    for field in required_fields:
        if not data.get(field):
            return jsonify({'error': f'Missing required field: {field}'}), 400
    
    # Check if ID already exists
    check_query = "SELECT id_number FROM RESIDENTDATA WHERE id_number = ?"
    existing = execute_query(check_query, (data['id_number'],), fetch=True)
    
    if existing:
        return jsonify({'error': 'ID number already exists in database'}), 400
    
    # Insert new resident
    birth_date = data.get('birth_date', None)
    if birth_date:
        query = """
            INSERT INTO RESIDENTDATA (id_number, full_name, address, gender, birth_date)
            VALUES (?, ?, ?, ?, TO_DATE(?, 'YYYY-MM-DD'))
        """
        execute_query(query, (
            data['id_number'],
            data['full_name'],
            data['address'],
            data['gender'],
            birth_date
        ))
    else:
        query = """
            INSERT INTO RESIDENTDATA (id_number, full_name, address, gender)
            VALUES (?, ?, ?, ?)
        """
        execute_query(query, (
            data['id_number'],
            data['full_name'],
            data['address'],
            data['gender']
        ))
    
    log_action(0, 'ADD_RESIDENT', f'Admin added resident: {data["full_name"]} ({data["id_number"]})')
    
    return jsonify({
        'message': 'Resident added successfully',
        'id_number': data['id_number']
    }), 201


@admin_bp.route('/residents/<id_number>', methods=['DELETE'])
def delete_resident(id_number):
    """Delete resident from database"""
    is_admin, _ = verify_admin(request.headers.get('Authorization'))
    if not is_admin:
        return jsonify({'error': 'Unauthorized'}), 403
    
    try:
        # Check if resident exists
        check_query = "SELECT full_name FROM RESIDENTDATA WHERE id_number = ?"
        rows = execute_query(check_query, (id_number,), fetch=True)
        
        if not rows:
            return jsonify({'error': 'Resident not found'}), 404
        
        full_name = rows[0]['full_name']
        
        # Delete resident
        delete_query = "DELETE FROM RESIDENTDATA WHERE id_number = ?"
        execute_query(delete_query, (id_number,))
        
        log_action(0, 'DELETE_RESIDENT', f'Admin deleted resident: {full_name} ({id_number})')
        
        return jsonify({'message': f'Resident {full_name} deleted successfully'}), 200
    except Exception as e:
        return jsonify({'error': str(e)}), 500


@admin_bp.route('/applications', methods=['GET'])
def get_all_applications():
    """Get all applications in system"""
    is_admin, _ = verify_admin(request.headers.get('Authorization'))
    if not is_admin:
        return jsonify({'error': 'Unauthorized'}), 403
    
    query = """
        SELECT app_id, full_name, id_number, status, submitted_at
        FROM PASSPORT_APP.APPLICATIONS
        ORDER BY submitted_at DESC
    """
    
    try:
        rows = execute_query(query, fetch=True)
        applications = []
        for row in rows:
            applications.append({
                'application_id': row['app_id'],
                'resident_name': row['full_name'],
                'id_number': row['id_number'],
                'status': row['status'],
                'submitted_at': row['submitted_at'].strftime('%Y-%m-%d %H:%M:%S') if row['submitted_at'] else None
            })
        return jsonify({'applications': applications, 'total': len(applications)}), 200
    except Exception as e:
        import traceback
        print(f"ERROR in get_all_applications: {str(e)}")
        traceback.print_exc()
        return jsonify({'error': str(e)}), 500


@admin_bp.route('/applications', methods=['POST'])
def add_application():
    """Add new application for a resident"""
    is_admin, _ = verify_admin(request.headers.get('Authorization'))
    if not is_admin:
        return jsonify({'error': 'Unauthorized'}), 403
    
    data = request.get_json()
    
    # Validate required fields
    required_fields = ['id_number', 'full_name']
    for field in required_fields:
        if not data.get(field):
            return jsonify({'error': f'Missing required field: {field}'}), 400
    
    try:
        # Insert new application
        query = """
            INSERT INTO Applications (id_number, full_name, address, gender, status, submitted_at)
            VALUES (?, ?, ?, ?, ?, SYSDATE)
        """
        execute_query(query, (
            data['id_number'],
            data['full_name'],
            data.get('address', ''),
            data.get('gender', ''),
            data.get('status', 'SUBMITTED')
        ))
        
        log_action(0, 'ADD_APPLICATION', f'Admin added application for: {data["full_name"]} ({data["id_number"]})')
        
        return jsonify({
            'message': 'Application added successfully',
            'id_number': data['id_number']
        }), 201
    except Exception as e:
        import traceback
        print(f"ERROR in add_application: {str(e)}")
        traceback.print_exc()
        return jsonify({'error': str(e)}), 500


@admin_bp.route('/applications/<int:app_id>', methods=['DELETE'])
def delete_application(app_id):
    """Delete application - DISABLED, read-only"""
    is_admin, _ = verify_admin(request.headers.get('Authorization'))
    if not is_admin:
        return jsonify({'error': 'Unauthorized'}), 403
    
    return jsonify({'error': 'Cannot delete applications'}), 403


@admin_bp.route('/stats', methods=['GET'])
def get_system_stats():
    """Get system statistics"""
    is_admin, _ = verify_admin(request.headers.get('Authorization'))
    if not is_admin:
        return jsonify({'error': 'Unauthorized'}), 403
    
    try:
        # Count users
        user_query = "SELECT COUNT(*) as count FROM Users"
        user_rows = execute_query(user_query, fetch=True)
        user_count = user_rows[0]['count'] if user_rows else 0
        
        # Count residents
        resident_query = "SELECT COUNT(*) as count FROM ResidentData"
        resident_rows = execute_query(resident_query, fetch=True)
        resident_count = resident_rows[0]['count'] if resident_rows else 0
        
        # Count applications
        app_query = "SELECT COUNT(*) as count FROM Applications"
        app_rows = execute_query(app_query, fetch=True)
        app_count = app_rows[0]['count'] if app_rows else 0
        
        # Count applications by status
        status_query = """
            SELECT status, COUNT(*) as count
            FROM Applications
            GROUP BY status
        """
        status_rows = execute_query(status_query, fetch=True)
        status_stats = {}
        for row in status_rows:
            status_stats[row['status']] = row['count']
        
        return jsonify({
            'users': user_count,
            'residents': resident_count,
            'applications': app_count,
            'application_status': status_stats
        }), 200
    except Exception as e:
        return jsonify({'error': str(e)}), 500


@admin_bp.route('/audit-logs', methods=['GET'])
def get_audit_logs():
    """Get audit logs"""
    is_admin, _ = verify_admin(request.headers.get('Authorization'))
    if not is_admin:
        return jsonify({'error': 'Unauthorized'}), 403
    
    limit = request.args.get('limit', 100, type=int)
    
    query = f"""
        SELECT log_id, user_id, action, details, timestamp
        FROM PASSPORT_APP.AuditLog
        ORDER BY timestamp DESC
        FETCH FIRST {limit} ROWS ONLY
    """
    
    try:
        rows = execute_query(query, fetch=True)
        logs = []
        for row in rows:
            logs.append({
                'log_id': row['log_id'],
                'user_id': row['user_id'],
                'action': row['action'],
                'details': row['details'],
                'timestamp': row['timestamp'].strftime('%Y-%m-%d %H:%M:%S') if row['timestamp'] else None
            })
        return jsonify({'logs': logs, 'total': len(logs)}), 200
    except Exception as e:
        return jsonify({'error': str(e)}), 500
