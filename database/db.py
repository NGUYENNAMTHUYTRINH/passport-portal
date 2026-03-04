"""
Oracle database connection module
Connects to Oracle 23ai Free Edition
"""
import oracledb
import os
from datetime import datetime
import threading

# Oracle connection settings from environment variables
DB_HOST = os.getenv('DB_HOST', 'localhost')
DB_PORT = int(os.getenv('DB_PORT', 1521))
DB_SERVICE = os.getenv('DB_SERVICE', 'FREEPDB1')
# Service account for public operations (application submission, status check)
DB_SERVICE_USERNAME = os.getenv('DB_USERNAME', 'PASSPORT_APP')
DB_SERVICE_PASSWORD = os.getenv('DB_PASSWORD', 'Pass1234')

# Thread-local storage for client IP context
_client_ip_context = threading.local()

# Initialize Oracle client (thick mode - comment out for Docker/thin mode)
try:
    oracledb.init_oracle_client()
except Exception:
    pass  # Use thin mode if instant client not available

def set_client_ip(client_ip):
    """
    Set client IP address in thread-local storage for database context
    Called by Flask middleware to propagate client IP to database
    
    Args:
        client_ip: Client IP address (e.g., "203.x.x.x")
    """
    _client_ip_context.ip = client_ip

def get_client_ip():
    """
    Get client IP from thread-local storage
    
    Returns:
        Client IP address or None if not set
    """
    return getattr(_client_ip_context, 'ip', None)

def get_connection(username=None, password=None, ols_label=None):
    """Get Oracle connection
    
    Args:
        username: Database username (if None, uses service account)
        password: Database password (if None, uses service account)
        ols_label: OLS session label to set (e.g., 'S:PI,AD' for XD operations)
    
    Returns:
        Oracle connection with appropriate user privileges
    """
    try:
        dsn = oracledb.makedsn(DB_HOST, DB_PORT, service_name=DB_SERVICE)
        # Use provided credentials or fall back to service account
        db_user = username if username else DB_SERVICE_USERNAME
        db_pass = password if password else DB_SERVICE_PASSWORD
        conn = oracledb.connect(user=db_user, password=db_pass, dsn=dsn)
        
        # Set current schema to PASSPORT_APP for all users
        # This ensures queries like "SELECT FROM Applications" work for any user
        cursor = conn.cursor()
        cursor.execute("ALTER SESSION SET CURRENT_SCHEMA=PASSPORT_APP")
        
        # Set timezone to Vietnam (UTC+7) for correct timestamps
        cursor.execute("ALTER SESSION SET TIME_ZONE = '+07:00'")
        
        # Set OLS session label if provided (required for updating rows with different labels)
        # PASSPORT_APP has READ,WRITEUP,WRITEDOWN privileges, but still needs correct session label
        # to access rows with different OLS labels
        if ols_label:
            cursor.execute(f"BEGIN SA_SESSION.SET_LABEL('PASSPORT_POLICY', '{ols_label}'); END;")
            print(f"OLS session label set to: {ols_label}")

        
        # Set client IP context in Oracle for ODV IP-based access control
        # This allows the INTERNAL_NETWORK_RULE to check the actual client IP
        # instead of the database connection IP (which is always 127.0.0.1 from Flask container)
        client_ip = get_client_ip()
        if client_ip:
            try:
                # Call PASSPORT_APP.SET_CLIENT_IP_CONTEXT stored procedure
                cursor.execute("BEGIN PASSPORT_APP.SET_CLIENT_IP_CONTEXT(:1); END;", (client_ip,))
                # print(f"Client IP context set to: {client_ip}")
            except oracledb.Error as e:
                # If procedure doesn't exist or context can't be set, continue with default behavior
                print(f"Warning: Could not set client IP context: {e}")
        
        cursor.close()
        
        return conn
    except oracledb.Error as e:
        print(f"Oracle connection error: {e}")
        raise

def execute_query(query, params=None, fetch=False, username=None, password=None, ols_label=None):
    """
    Execute query - compatible with existing API code
    Note: Oracle uses :1, :2 for positional params, but we can also use named params
    
    Args:
        query: SQL query string
        params: Query parameters
        fetch: Whether to fetch results
        username: Database username for connection (enforces VPD/OLS)
        password: Database password for connection
        ols_label: OLS session label (e.g., 'S:PI,AD' for updating VERIFIED apps)
    """
    conn = get_connection(username, password, ols_label)
    cursor = conn.cursor()
    
    try:
        # Convert ? placeholders to Oracle style :1, :2, etc.
        if params and '?' in query:
            # Count ? and replace with :1, :2, etc.
            for i in range(len(params)):
                query = query.replace('?', f':{i+1}', 1)
        
        if params:
            cursor.execute(query, params)
        else:
            cursor.execute(query)
        
        if fetch:
            # Fetch all rows and convert to dict-like objects
            columns = [col[0].lower() for col in cursor.description]
            rows = cursor.fetchall()
            # Return list of dict-like objects
            result = []
            for row in rows:
                result.append(dict(zip(columns, row)))
            return result
        else:
            conn.commit()
            rowcount = cursor.rowcount
            return rowcount
    except oracledb.Error as e:
        print(f"="*60)
        print(f"DATABASE ERROR in execute_query()")
        print(f"Connected as: {username if username else DB_SERVICE_USERNAME}")
        print(f"Query: {query[:200]}...")  # First 200 chars
        print(f"Oracle Error Code: {e.args[0].code if hasattr(e.args[0], 'code') else 'N/A'}")
        print(f"Oracle Error Message: {e}")
        print(f"="*60)
        conn.rollback()
        
        # Check for ODV working hours violation (ORA-47306)
        if hasattr(e.args[0], 'code') and e.args[0].code == 47306:
            raise Exception("WORKING_HOURS_VIOLATION: Truy cập tài khoản chỉ được phép trong giờ làm việc (07:00 - 22:00)")
        
        raise
    finally:
        cursor.close()
        conn.close()

def execute_insert_returning(query, params, returning_col='app_id', username=None, password=None):
    """Execute INSERT and return the generated ID
    
    Args:
        query: SQL query string
        params: Query parameters
        returning_col: Column name to return
        username: Database username for connection
        password: Database password for connection
    """
    conn = get_connection(username, password)
    cursor = conn.cursor()
    
    try:
        # Convert ? placeholders to Oracle style
        if params and '?' in query:
            for i in range(len(params)):
                query = query.replace('?', f':{i+1}', 1)
        
        # Add RETURNING clause for Oracle
        return_var = cursor.var(oracledb.NUMBER)
        query = query.rstrip(';') + f' RETURNING {returning_col} INTO :{len(params)+1}'
        
        if params:
            cursor.execute(query, list(params) + [return_var])
        else:
            cursor.execute(query, [return_var])
        
        conn.commit()
        return int(return_var.getvalue()[0])
    except oracledb.Error as e:
        print(f"Insert error: {e}")
        conn.rollback()
        raise
    finally:
        cursor.close()
        conn.close()

def test_connection():
    """Test Oracle connection"""
    try:
        conn = get_connection()
        cursor = conn.cursor()
        cursor.execute("SELECT 'Connected to Oracle' FROM DUAL")
        result = cursor.fetchone()
        cursor.close()
        conn.close()
        return True, result[0]
    except Exception as e:
        return False, str(e)

# Test connection on import
if __name__ == '__main__':
    success, msg = test_connection()
    print(f"Connection test: {msg}")