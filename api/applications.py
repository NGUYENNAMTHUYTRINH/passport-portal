"""
Applications API - Oracle version
"""
from flask import Blueprint, request, jsonify
from database.db import execute_query
from utils.auth_utils import require_auth, require_role
from utils.audit_utils import log_action
from utils.crypto_utils import encrypt_data, decrypt_data, encrypt_dict_fields, decrypt_dict_fields
from datetime import datetime, timedelta
import traceback

# Sensitive fields that should be encrypted
SENSITIVE_FIELDS = ['id_number', 'full_name', 'address', 'phone', 'email']

# Vietnam timezone offset (UTC+7)
VN_TIMEZONE_OFFSET = timedelta(hours=7)

def to_vietnam_time(dt):
    """Convert database datetime (UTC) to Vietnam timezone (UTC+7)"""
    if dt is None:
        return None
    if isinstance(dt, datetime):
        return (dt + VN_TIMEZONE_OFFSET).isoformat()
    return str(dt)

applications_bp = Blueprint('applications', __name__, url_prefix='/api/applications')


@applications_bp.route('', methods=['POST'])
def submit_application():
    """Submit new application (public)"""
    data = request.get_json()
    
    # Validate required fields
    required_fields = ['full_name', 'address', 'gender', 'id_number', 'phone', 'email']
    for field in required_fields:
        if not data.get(field):
            return jsonify({'error': f'Missing required field: {field}'}), 400
    
    # Check if ID exists in resident data
    check_query = "SELECT id_number FROM PASSPORT_APP.RESIDENTDATA WHERE id_number = ?"
    try:
        resident_rows = execute_query(check_query, (data['id_number'],), fetch=True)
    except Exception as e:
        print(f"Check ID error: {e}")
        return jsonify({'error': 'Database error checking ID'}), 500
    
    if not resident_rows:
        return jsonify({'error': 'ID number not found in resident database'}), 400
    
    # Encrypt sensitive fields before storing (includes id_number now)
    encrypted_data = encrypt_dict_fields(data, SENSITIVE_FIELDS)
    
    # INSERT with OLS_LABEL for OLS policy enforcement
    # Label 'C:PI' = CONFIDENTIAL + PERSONAL_INFO (for XT_USER to see SUBMITTED apps)
    # Using numeric string to ensure proper type conversion
    label_value = '2000'  # C:PI label as string
    
    query = """
        INSERT INTO PASSPORT_APP.APPLICATIONS 
        (full_name, address, gender, id_number, phone, email, status, submitted_at, OLS_LABEL)
        VALUES (?, ?, ?, ?, ?, ?, 'SUBMITTED', SYSDATE, TO_NUMBER(?))
    """
    
    params = (
        encrypted_data['full_name'],
        encrypted_data['address'],
        data['gender'],  # Not sensitive
        encrypted_data['id_number'],  # Now encrypted
        encrypted_data['phone'],
        encrypted_data['email'],
        label_value  # OLS label for SUBMITTED status
    )
    
    try:
        execute_query(query, params)
    except Exception as e:
        print(f"Insert error: {e}")
        return jsonify({'error': 'Database error submitting application'}), 500
    
    # Get app_id (dict access for Oracle)
    id_rows = execute_query("SELECT MAX(app_id) as max_id FROM Applications", fetch=True)
    app_id = id_rows[0]['max_id']
    
    return jsonify({
        'app_id': app_id,
        'status': 'SUBMITTED',
        'message': 'Application submitted successfully'
    }), 201


@applications_bp.route('/status', methods=['GET'])
def check_status():
    """Check application status (public)"""
    app_id = request.args.get('id')
    
    if not app_id:
        return jsonify({'error': 'Application ID required'}), 400
    
    query = "SELECT app_id, status, submitted_at, verified_at, approved_at FROM PASSPORT_APP.APPLICATIONS WHERE app_id = ?"
    rows = execute_query(query, (app_id,), fetch=True)
    
    if not rows:
        return jsonify({'error': 'Application not found'}), 404
    
    row = rows[0]
    
    return jsonify({
        'app_id': row['app_id'],
        'status': row['status'],
        'submitted_at': to_vietnam_time(row['submitted_at']),
        'verified_at': to_vietnam_time(row['verified_at']),
        'approved_at': to_vietnam_time(row['approved_at'])
    }), 200


@applications_bp.route('/stats', methods=['GET'])
@require_auth
def get_application_stats(current_user):
    """Get application statistics by status
    
    Database VPD/OLS policies automatically filter data:
    - XT sees SUBMITTED, VERIFIED (VPD policy)
    - XD sees VERIFIED, APPROVED, REJECTED (VPD policy)
    - LT sees APPROVED, REJECTED, ARCHIVED (VPD policy)
    - GS sees all statuses (highest clearance)
    """
    # Get database credentials from JWT
    db_username = current_user.get('db_username')
    db_password = current_user.get('db_password')
    role = current_user.get('role')
    
    # Query as the actual user - VPD/OLS policies enforce filtering
    query = """
        SELECT status, COUNT(*) as count 
        FROM PASSPORT_APP.APPLICATIONS 
        GROUP BY status
    """
    rows = execute_query(query, fetch=True, username=db_username, password=db_password)
    
    stats = {}
    total = 0
    
    for row in rows:
        status = row['status']
        count = row['count']
        stats[status] = count
        total += count
    
    # Add today's count for XT (verified today)
    today_verified = 0
    if role == 'XT':
        today_query = """
            SELECT COUNT(*) as cnt FROM PASSPORT_APP.APPLICATIONS 
            WHERE TRUNC(verified_at) = TRUNC(SYSDATE)
        """
        # Query with service account (no username/password) to bypass OLS
        today_rows = execute_query(today_query, fetch=True)
        if today_rows:
            today_verified = today_rows[0]['cnt'] or 0
    
    return jsonify({
        'stats': stats,
        'total': total,
        'today_verified': today_verified if role == 'XT' else None
    }), 200


@applications_bp.route('', methods=['GET'])
@require_auth
def list_Applications(current_user):
    """List Applications based on role with search/filter support
    
    Database VPD/OLS policies automatically filter data by user.
    No application-level filtering needed.
    
    Query Parameters:
        status: Filter by application status
        search: Search by name or ID number (XT/XD/GS only)
        date_from: Filter by submitted date (YYYY-MM-DD)
        date_to: Filter by submitted date (YYYY-MM-DD)
    """
    status_filter = request.args.get('status')
    search = request.args.get('search', '').strip()
    date_from = request.args.get('date_from')
    date_to = request.args.get('date_to')
    role = current_user['role']
    
    # Get database credentials from JWT
    db_username = current_user.get('db_username')
    db_password = current_user.get('db_password')
    
    # Build query - VPD policies handle role-based filtering
    params = []
    
    if role == 'LT':
        # LT sees limited data without rejection_reason for security
        base_query = "SELECT app_id, status, submitted_at, approved_at, archived_at FROM PASSPORT_APP.APPLICATIONS WHERE 1=1"
    else:
        # XT, XD, GS see full application data
        base_query = "SELECT app_id, full_name, gender, id_number, status, submitted_at FROM PASSPORT_APP.APPLICATIONS WHERE 1=1"
    
    # Add status filter (special handling for ARCHIVED status)
    if status_filter:
        if status_filter == 'ARCHIVED':
            # For archived, filter by archived_at IS NOT NULL
            base_query += " AND archived_at IS NOT NULL"
        else:
            # For other statuses, filter by status AND not archived
            base_query += " AND status = ? AND archived_at IS NULL"
            params.append(status_filter)
    else:
        # Default: exclude archived applications
        base_query += " AND archived_at IS NULL"
    
    # Note: Search is done AFTER decryption in Python because full_name is encrypted
    
    # Add date filters (Oracle needs TO_DATE for string comparison)
    if date_from:
        # HTML date input sends YYYY-MM-DD format
        base_query += " AND submitted_at >= TO_DATE(?, 'YYYY-MM-DD')"
        params.append(date_from)
    
    if date_to:
        # Add 1 day to include the entire end date
        base_query += " AND submitted_at < TO_DATE(?, 'YYYY-MM-DD') + 1"
        params.append(date_to)
    
    base_query += " ORDER BY submitted_at DESC"
    
    # Execute query as the logged-in user - VPD/OLS policies enforce access control
    rows = execute_query(base_query, tuple(params) if params else None, fetch=True, 
                        username=db_username, password=db_password)
    
    applications_list = []
    for row in rows:
        if role == 'LT':
            applications_list.append({
                'app_id': row['app_id'],
                'status': row['status'],
                'submitted_at': to_vietnam_time(row['submitted_at']),
                'approved_at': to_vietnam_time(row['approved_at']),
                'archived_at': to_vietnam_time(row['archived_at']) if row.get('archived_at') else None
            })
        else:
            # Decrypt sensitive fields first (including id_number)
            decrypted_name = decrypt_data(row['full_name']) if role in ['XT', 'XD', 'GS'] else row['full_name']
            decrypted_id = decrypt_data(row['id_number']) if role in ['XT', 'XD', 'GS'] else row['id_number']
            
            app_data = {
                'app_id': row['app_id'],
                'full_name': decrypted_name,
                'gender': row['gender'],
                'id_number': decrypted_id,
                'status': row['status'],
                'submitted_at': to_vietnam_time(row['submitted_at'])
            }
            
            # Apply search filter AFTER decryption (search by name or id_number)
            if search and role in ['XT', 'XD', 'GS']:
                search_lower = search.lower()
                name_match = decrypted_name and search_lower in decrypted_name.lower()
                id_match = decrypted_id and search_lower in decrypted_id.lower()
                if not (name_match or id_match):
                    continue  # Skip this application if no match
            
            applications_list.append(app_data)
    
    return jsonify({'applications': applications_list}), 200


@applications_bp.route('/<int:app_id>', methods=['GET'])
@require_auth
def get_application(app_id, current_user):
    """Get application details (VPD/OLS policies enforce access)"""
    try:
        role = current_user['role']
        
        # Get database credentials from JWT
        db_username = current_user.get('db_username')
        db_password = current_user.get('db_password')
        
        query = """
            SELECT a.app_id, a.full_name, a.address, a.gender, a.id_number, a.phone, a.email,
                   a.status, a.submitted_at, a.verified_at, a.approved_at, a.rejection_reason,
                   a.verification_notes, a.verified_by, u.username as verified_by_username
            FROM PASSPORT_APP.APPLICATIONS a
            LEFT JOIN PASSPORT_APP.USERS u ON a.verified_by = u.user_id
            WHERE a.app_id = ?
        """
        
        # Query as the logged-in user - VPD/OLS enforce access control
        rows = execute_query(query, (app_id,), fetch=True, username=db_username, password=db_password)
        
        if not rows:
            return jsonify({'error': 'Application not found'}), 404
        
        row = rows[0]
        
        # Role-based data filtering
        if role == 'LT':
            return jsonify({
                'app_id': row['app_id'],
                'status': row['status'],
                'submitted_at': to_vietnam_time(row['submitted_at']),
                'verified_at': to_vietnam_time(row['verified_at']),
                'approved_at': to_vietnam_time(row['approved_at']),
                'verified_by_username': row.get('verified_by_username')
            }), 200
        
        # XT and XD see full data (with decryption for authorized users)
        app_data = {
            'app_id': row['app_id'],
            'full_name': row['full_name'],
            'address': row['address'],
            'gender': row['gender'],
            'id_number': row['id_number'],
            'phone': row['phone'],
            'email': row['email'],
            'status': row['status'],
            'submitted_at': to_vietnam_time(row['submitted_at']),
            'verified_at': to_vietnam_time(row['verified_at']),
            'approved_at': to_vietnam_time(row['approved_at']),
            'rejection_reason': row.get('rejection_reason'),
            'verification_notes': row.get('verification_notes'),
            # Only XT and GS can see who verified (security principle)
            'verified_by': row.get('verified_by') if role in ['XT', 'GS'] else None,
            'verified_by_username': row.get('verified_by_username') if role in ['XT', 'GS'] else None
        }
        
        # Decrypt sensitive fields for authorized roles (XT, XD, GS)
        if role in ['XT', 'XD', 'GS']:
            app_data = decrypt_dict_fields(app_data, SENSITIVE_FIELDS)
        
        # XT additionally sees resident data for comparison
        # Use decrypted id_number to query ResidentData
        if role == 'XT':
            # Get decrypted id_number for resident lookup
            decrypted_id = app_data.get('id_number') or decrypt_data(row['id_number'])
            resident_query = "SELECT id_number, full_name, address, gender FROM PASSPORT_APP.RESIDENTDATA WHERE id_number = ?"
            resident_rows = execute_query(resident_query, (decrypted_id,), fetch=True)
            
            if resident_rows:
                resident_row = resident_rows[0]
                app_data['resident_data'] = {
                    'id_number': resident_row['id_number'],
                    'full_name': resident_row['full_name'],
                    'address': resident_row['address'],
                    'gender': resident_row['gender']
                }
        
        return jsonify(app_data), 200
    
    except Exception as e:
        print(f"Error in get_application: {e}")
        import traceback
        traceback.print_exc()
        return jsonify({'error': f'Server error: {str(e)}'}), 500


@applications_bp.route('/<int:app_id>/verify', methods=['PUT'])
@require_auth
@require_role('XT')
def verify_application(app_id, current_user):
    """Verify application (XT only)
    
    XT verifies the application by comparing with resident data.
    Status changes from SUBMITTED -> VERIFIED.
    Application is then forwarded to XD for approval.
    """
    try:
        data = request.get_json() or {}
        comments = data.get('comments', '')
        
        # Get database credentials from JWT
        db_username = current_user.get('db_username')
        db_password = current_user.get('db_password')
        
        print(f"[VERIFY] Starting verification for app_id={app_id}, user={db_username}")
        
        # First check if application exists and is in SUBMITTED status
        check_query = "SELECT app_id, status FROM APPLICATIONS WHERE app_id = :1"
        check_rows = execute_query(check_query, (app_id,), fetch=True, 
                                  username=db_username, password=db_password)
        
        print(f"[VERIFY] Check query returned: {check_rows}")
        
        if not check_rows:
            return jsonify({'error': 'Application not found'}), 404
        
        if check_rows[0]['status'] != 'SUBMITTED':
            return jsonify({'error': 'Application is not in SUBMITTED status'}), 400
        
        # Update the application status to VERIFIED (use SYSDATE for Oracle)
        # Use service account for UPDATE to avoid VPD policy conflicts
        # Role-based access is already enforced by @require_role('XT') decorator
        # Update OLS_LABEL from C:PI (2000) to S:PI,AD (3000) for XD to see
        label_s_pi_ad = 3000  # S:PI,AD label for VERIFIED status
        query = """
            UPDATE APPLICATIONS
            SET status = 'VERIFIED', verified_by = :1, verified_at = SYSDATE, 
                verification_notes = :2, OLS_LABEL = :3
            WHERE app_id = :4 AND status = 'SUBMITTED'
        """
        
        params = (current_user['user_id'], comments if comments else None, label_s_pi_ad, app_id)
        print(f"[VERIFY] Executing update with params: {params}")
        # Use service account with C:PI label to update SUBMITTED apps
        rowcount = execute_query(query, params, ols_label='C:PI')
        print(f"[VERIFY] Update returned rowcount: {rowcount}")
        
        if rowcount == 0:
            return jsonify({'error': 'Failed to verify application'}), 500
        
        # Log action with comments
        details = f'Verified application #{app_id}'
        if comments:
            details += f' | Notes: {comments}'
        
        log_action(
            current_user['user_id'], 
            'VERIFY_APPLICATION', 
            details,
            ip_address=request.remote_addr
        )
        
        return jsonify({
            'message': 'Application verified successfully',
            'app_id': app_id,
            'status': 'VERIFIED',
            'verified_by': current_user['username']
        }), 200
        
    except Exception as e:
        error_msg = str(e)
        error_trace = traceback.format_exc()
        print(f"="*60)
        print(f"VERIFY ERROR - Application #{app_id}")
        print(f"User: {current_user.get('username')} (db: {current_user.get('db_username')})")
        print(f"Error Type: {type(e).__name__}")
        print(f"Error Message: {error_msg}")
        print(f"Full Traceback:\n{error_trace}")
        print(f"="*60)
        return jsonify({
            'error': 'Database error during verification',
            'details': error_msg
        }), 500


@applications_bp.route('/<int:app_id>/approve', methods=['PUT'])
@require_auth
@require_role('XD')
def approve_application(app_id, current_user):
    """Approve application (XD only)
    
    Role-based access enforced by @require_role decorator.
    Uses service account to bypass VPD check option conflicts.
    Updates OLS_LABEL to UC:AD (1100) for LT_USER to archive.
    Requires OLS session label S:PI,AD to update VERIFIED apps.
    """
    try:
        # Get XD database credentials from JWT
        db_username = current_user.get('db_username')
        db_password = current_user.get('db_password')
        
        label_uc = 1000  # UC label (UNCLASSIFIED) for APPROVED/REJECTED apps - readable by LT_USER
        
        query = """
            UPDATE APPLICATIONS
            SET status = 'APPROVED', 
                approved_by = ?, 
                approved_at = SYSDATE,
                OLS_LABEL = ?
            WHERE app_id = ? AND status = 'VERIFIED'
        """
        
        params = (current_user['user_id'], label_uc, app_id)

        rowcount = execute_query(query, params, ols_label='S:PI,AD')
        
        if rowcount == 0:
            return jsonify({'error': 'Application not found or not verified'}), 404
        
        log_action(current_user['user_id'], 'APPROVE_APPLICATION', f'Approved application #{app_id}')
        
        return jsonify({
            'message': 'Application approved successfully',
            'app_id': app_id,
            'status': 'APPROVED'
        }), 200
    except Exception as e:
        error_msg = str(e)
        error_trace = traceback.format_exc()
        print(f"="*60)
        print(f"APPROVE ERROR - Application #{app_id}")
        print(f"User: {current_user.get('username')} (db: {current_user.get('db_username')})")
        print(f"Error Type: {type(e).__name__}")
        print(f"Error Message: {error_msg}")
        print(f"Full Traceback:\n{error_trace}")
        print(f"="*60)
        return jsonify({
            'error': 'Database error during approval',
            'details': error_msg
        }), 500


@applications_bp.route('/<int:app_id>/reject', methods=['PUT'])
@require_auth
@require_role('XD')
def reject_application(app_id, current_user):
    """Reject application (XD only)
    
    Role-based access enforced by @require_role decorator.
    Uses service account to bypass VPD check option conflicts.
    Records rejection reason in the application record.
    Updates OLS_LABEL to UC:AD (1100) for LT_USER to archive.
    Requires OLS session label S:PI,AD to update VERIFIED apps.
    """
    try:
        data = request.get_json() or {}
        reason = data.get('reason', '').strip()
        
        if not reason:
            return jsonify({'error': 'Rejection reason is required'}), 400
        
        # Get XD database credentials from JWT
        db_username = current_user.get('db_username')
        db_password = current_user.get('db_password')
        
        label_uc = 1000  # UC label (UNCLASSIFIED) for APPROVED/REJECTED apps - readable by LT_USER
        
        query = """
            UPDATE APPLICATIONS
            SET status = 'REJECTED', 
                approved_by = ?, 
                approved_at = SYSDATE,
                rejection_reason = ?,
                OLS_LABEL = ?
            WHERE app_id = ? AND status = 'VERIFIED'
        """
        
        params = (current_user['user_id'], reason, label_uc, app_id)

        rowcount = execute_query(query, params, ols_label='S:PI,AD')
        
        if rowcount == 0:
            return jsonify({'error': 'Application not found or not verified'}), 404
        
        log_action(current_user['user_id'], 'REJECT_APPLICATION', f'Rejected application #{app_id}: {reason}')
        
        return jsonify({
            'message': 'Application rejected',
            'app_id': app_id,
            'status': 'REJECTED'
        }), 200
    except Exception as e:
        error_msg = str(e)
        error_trace = traceback.format_exc()
        print(f"="*60)
        print(f"REJECT ERROR - Application #{app_id}")
        print(f"User: {current_user.get('username')} (db: {current_user.get('db_username')})")
        print(f"Error Type: {type(e).__name__}")
        print(f"Error Message: {error_msg}")
        print(f"Full Traceback:\n{error_trace}")
        print(f"="*60)
        return jsonify({
            'error': 'Database error during rejection',
            'details': error_msg
        }), 500


@applications_bp.route('/<int:app_id>/archive', methods=['PUT'])
@require_auth
@require_role('LT')
def archive_application(app_id, current_user):
    """Archive application (LT only)
    
    Archives the application by setting archived_at timestamp.
    Keeps original status (APPROVED/REJECTED) for reference.
    Sends email notification to applicant.
    Role-based access enforced by @require_role decorator.
    Uses service account to bypass VPD check option conflicts.
    Uses OLS label UC:AD to update APPROVED/REJECTED apps.
    """
    from utils.email_utils import send_passport_notification
    
    # First, get application details before archiving
    # Use UC:AD label since APPROVED/REJECTED apps have UC:AD label
    app_query = """
        SELECT full_name, email, status
        FROM PASSPORT_APP.APPLICATIONS
        WHERE app_id = :1 AND status IN ('APPROVED', 'REJECTED') AND archived_at IS NULL
    """
    app_rows = execute_query(app_query, (app_id,), fetch=True, ols_label='UC:AD')
    
    if not app_rows:
        # Provide diagnostic information when archive pre-check fails
        status_rows = execute_query("SELECT status, archived_at FROM PASSPORT_APP.APPLICATIONS WHERE app_id = :1", (app_id,), fetch=True)
        if status_rows:
            st = status_rows[0].get('status')
            arch = status_rows[0].get('archived_at')
            return jsonify({'error': 'Application not ready for archival', 'current_status': st, 'archived_at': arch}), 400
        else:
            return jsonify({'error': 'Application not found or not ready for archival'}), 404
    
    app_data = app_rows[0]
    encrypted_name = app_data['full_name']
    encrypted_email = app_data['email']
    status = app_data['status']
    
    # Decrypt sensitive fields
    applicant_name = decrypt_data(encrypted_name)
    applicant_email = decrypt_data(encrypted_email)
    
    # Archive the application with C:AD label (higher than LT_USER clearance)
    # This makes ARCHIVED records invisible to LT_USER (max_read=UC:AD)
    update_query = """
        UPDATE APPLICATIONS
        SET archived_at = SYSDATE
        WHERE app_id = :1 AND status IN ('APPROVED', 'REJECTED') AND archived_at IS NULL
    """
    rowcount = execute_query(update_query, (app_id,), ols_label='C:AD')
    
    if rowcount == 0:
        return jsonify({'error': 'Failed to archive application'}), 500
    
    log_action(current_user['user_id'], 'ARCHIVE_APPLICATION', f'Archived application #{app_id}')
    
    # Send email notification
    email_sent = False
    email_message = ""
    
    if applicant_email:
        try:
            email_sent, email_message = send_passport_notification(
                recipient_email=applicant_email,
                applicant_name=applicant_name,
                app_id=app_id,
                status=status
            )
            
            if email_sent:
                log_action(current_user['user_id'], 'EMAIL_SENT', 
                          f'Email notification sent to {applicant_email} for application #{app_id}')
            else:
                log_action(current_user['user_id'], 'EMAIL_FAILED', 
                          f'Failed to send email for application #{app_id}: {email_message}')
        except Exception as e:
            email_message = f"Email error: {str(e)}"
            log_action(current_user['user_id'], 'EMAIL_ERROR', 
                      f'Email exception for application #{app_id}: {str(e)}')
    else:
        email_message = "No email address available for this application"
    
    return jsonify({
        'message': 'Application archived successfully',
        'app_id': app_id,
        'status': status,
        'email_sent': email_sent,
        'email_message': email_message
    }), 200