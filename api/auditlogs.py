"""
Audit logs API - Simplified
"""
from flask import Blueprint, request, jsonify
from utils.auth_utils import require_auth, require_role
from utils.audit_utils import get_audit_logs

auditlogs_bp = Blueprint('auditlogs', __name__, url_prefix='/api/auditlogs')


@auditlogs_bp.route('', methods=['GET'])
@require_auth
@require_role('GS')
def list_audit_logs(current_user):
    """Get audit logs (GS only)"""
    limit = request.args.get('limit', 100, type=int)
    
    logs = get_audit_logs(limit=limit)
    
    return jsonify({'logs': logs}), 200


@auditlogs_bp.route('/<int:log_id>', methods=['GET'])
@require_auth
@require_role('GS')
def get_audit_log(log_id, current_user):
    """Get specific audit log (GS only)"""
    all_logs = get_audit_logs()
    
    log = next((l for l in all_logs if l['log_id'] == log_id), None)
    
    if not log:
        return jsonify({'error': 'Audit log not found'}), 404
    
    return jsonify(log), 200
