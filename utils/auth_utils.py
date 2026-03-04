"""
Simple authentication - NO encryption, NO bcrypt
"""
import jwt
from datetime import datetime, timedelta, UTC
from functools import wraps
from flask import request, jsonify

JWT_SECRET = 'simple-secret-key-for-development'


def generate_jwt(user_id, role, username, db_username=None, db_password=None):
    """Generate simple JWT with database credentials"""
    payload = {
        'user_id': user_id,
        'role': role,
        'username': username,
        'db_username': db_username or username.upper() + '_USER',
        'db_password': db_password or username.upper() + '_USER',
        'exp': datetime.now(UTC) + timedelta(hours=8),
    }
    return jwt.encode(payload, JWT_SECRET, algorithm='HS256')


def verify_jwt(token):
    """Verify JWT"""
    try:
        return jwt.decode(token, JWT_SECRET, algorithms=['HS256'])
    except:
        return None


def get_token_from_request():
    """Get token from Authorization header"""
    auth_header = request.headers.get('Authorization')
    if not auth_header:
        return None
    
    parts = auth_header.split()
    if len(parts) != 2 or parts[0].lower() != 'bearer':
        return None
    
    return parts[1]


def require_auth(f):
    """Require authentication"""
    @wraps(f)
    def decorated(*args, **kwargs):
        token = get_token_from_request()
        
        if not token:
            return jsonify({'error': 'Authentication required'}), 401
        
        payload = verify_jwt(token)
        
        if not payload:
            return jsonify({'error': 'Invalid token'}), 401
        
        kwargs['current_user'] = payload
        return f(*args, **kwargs)
    
    return decorated


def require_role(*allowed_roles):
    """Require specific role"""
    def decorator(f):
        @wraps(f)
        def decorated(*args, **kwargs):
            current_user = kwargs.get('current_user')
            
            if not current_user:
                return jsonify({'error': 'Authentication required'}), 401
            
            if current_user.get('role') not in allowed_roles:
                return jsonify({'error': 'Access denied'}), 403
            
            return f(*args, **kwargs)
        
        return decorated
    
    return decorator