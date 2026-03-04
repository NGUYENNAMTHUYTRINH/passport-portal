"""
Simple audit logging - Oracle version
"""
from database.db import execute_query


def log_action(user_id, action, details=None, ip_address=None):
    """Log action to database
    
    Args:
        user_id: ID of the user performing the action
        action: Type of action (e.g., 'LOGIN', 'VERIFY_APPLICATION')
        details: Additional details about the action
        ip_address: IP address of the client (optional)
    """
    try:
        # Use PASSPORT_APP with OLS label exemption (LABEL_DEFAULT allows INSERT)
        query = """
            INSERT INTO AUDITLOG (user_id, action, timestamp, details, ip_address) 
            VALUES (:1, :2, SYSDATE, :3, :4)
        """
        execute_query(query, (user_id, action, details, ip_address),
                     username='PASSPORT_APP', password='Pass1234')
    except Exception as e:
        print(f"Audit log error: {e}")


def get_audit_logs(filters=None, limit=100):
    """Get audit logs"""
    # Convert timestamp from UTC to Vietnam timezone (UTC+7)
    query = """
        SELECT al.log_id, al.user_id, u.username, al.action, 
               al.timestamp + INTERVAL '7' HOUR as timestamp, 
               al.details
        FROM AUDITLOG al
        JOIN USERS u ON al.user_id = u.user_id
        ORDER BY al.timestamp DESC
        FETCH FIRST ? ROWS ONLY
    """
    
    rows = execute_query(query, (limit,), fetch=True)
    
    logs = []
    for row in rows:
        logs.append({
            'log_id': row['log_id'],
            'user_id': row['user_id'],
            'username': row['username'],
            'action': row['action'],
            'timestamp': str(row['timestamp']) if row['timestamp'] else None,
            'details': row['details']
        })
    
    return logs