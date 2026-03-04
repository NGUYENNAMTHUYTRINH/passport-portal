"""
Database setup script
This script creates the database schema and inserts mock data with encrypted fields.
"""
import sys
import os
import oracledb
from datetime import datetime, date

# Add parent directory to path to import modules
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from dotenv import load_dotenv
from utils.crypto_utils import encrypt_data

# Load environment variables
load_dotenv()

# Database configuration
DB_HOST = os.getenv('DB_HOST', 'localhost')
DB_PORT = os.getenv('DB_PORT', '1521')
DB_SERVICE = os.getenv('DB_SERVICE', 'FREEPDB1')
DB_USERNAME = os.getenv('DB_USERNAME')
DB_PASSWORD = os.getenv('DB_PASSWORD')


def read_sql_file(filename):
    """Read SQL file contents"""
    with open(filename, 'r', encoding='utf-8') as f:
        return f.read()


def execute_sql_script(connection, script):
    """Execute SQL script with multiple statements"""
    cursor = connection.cursor()
    
    # Split by / for PL/SQL blocks
    statements = script.split('/')
    
    for statement in statements:
        statement = statement.strip()
        if statement and not statement.startswith('/*') and not statement.startswith('--'):
            try:
                # Handle multi-line statements
                if 'BEGIN' in statement or 'DECLARE' in statement:
                    cursor.execute(statement)
                else:
                    # For regular SQL, split by semicolon
                    for sub_stmt in statement.split(';'):
                        sub_stmt = sub_stmt.strip()
                        if sub_stmt:
                            cursor.execute(sub_stmt)
            except oracledb.Error as e:
                error_obj, = e.args
                if error_obj.code != 942:  # Ignore "table does not exist" errors during DROP
                    print(f"Warning: {error_obj.message}")
    
    cursor.close()


def insert_sample_applications(connection):
    """Insert sample applications with encrypted data"""
    cursor = connection.cursor()
    
    # Sample applications data
    applications = [
        {
            'full_name': 'Nguyen Van An',
            'address': '123 Nguyen Hue Street, District 1, Ho Chi Minh City',
            'gender': 'Male',
            'id_number': '111111111111',
            'phone': '+84 901 234 567',
            'email': 'nguyenvanan@example.com',
            'status': 'SUBMITTED',
            'submitted_at': date(2025, 11, 20)
        },
        {
            'full_name': 'Tran Thi Binh',
            'address': '456 Le Loi Street, District 3, Ho Chi Minh City',
            'gender': 'Female',
            'id_number': '222222222222',
            'phone': '+84 902 345 678',
            'email': 'tranthib@example.com',
            'status': 'VERIFIED',
            'submitted_at': date(2025, 11, 19),
            'verified_by': 1,
            'verified_at': date(2025, 11, 20)
        },
        {
            'full_name': 'Le Van Cuong',
            'address': '789 Pasteur Street, District 1, Ho Chi Minh City',
            'gender': 'Male',
            'id_number': '333333333333',
            'phone': '+84 903 456 789',
            'email': 'levancuong@example.com',
            'status': 'APPROVED',
            'submitted_at': date(2025, 11, 18),
            'verified_by': 1,
            'verified_at': date(2025, 11, 19),
            'approved_by': 2,
            'approved_at': date(2025, 11, 20)
        },
        {
            'full_name': 'Pham Thi Dung',
            'address': '321 Vo Van Tan Street, District 3, Ho Chi Minh City',
            'gender': 'Female',
            'id_number': '444444444444',
            'phone': '+84 904 567 890',
            'email': 'phamthidung@example.com',
            'status': 'REJECTED',
            'submitted_at': date(2025, 11, 17),
            'verified_by': 1,
            'verified_at': date(2025, 11, 18),
            'approved_by': 2,
            'approved_at': date(2025, 11, 18)
        }
    ]
    
    # Insert applications with encrypted fields
    for app in applications:
        # Encrypt sensitive fields
        encrypted_full_name = encrypt_data(app['full_name'])
        encrypted_address = encrypt_data(app['address'])
        encrypted_phone = encrypt_data(app['phone'])
        encrypted_email = encrypt_data(app['email'])
        
        query = """
            INSERT INTO Applications 
            (full_name, address, gender, id_number, phone, email, 
             status, submitted_at, verified_by, verified_at, approved_by, approved_at)
            VALUES 
            (:full_name, :address, :gender, :id_number, :phone, :email,
             :status, :submitted_at, :verified_by, :verified_at, :approved_by, :approved_at)
        """
        
        params = {
            'full_name': encrypted_full_name,
            'address': encrypted_address,
            'gender': app['gender'],
            'id_number': app['id_number'],
            'phone': encrypted_phone,
            'email': encrypted_email,
            'status': app['status'],
            'submitted_at': app['submitted_at'],
            'verified_by': app.get('verified_by'),
            'verified_at': app.get('verified_at'),
            'approved_by': app.get('approved_by'),
            'approved_at': app.get('approved_at')
        }
        
        cursor.execute(query, params)
    
    cursor.close()
    print("✓ Sample applications inserted with encrypted data")


def insert_sample_audit_logs(connection):
    """Insert sample audit logs"""
    cursor = connection.cursor()
    
    logs = [
        (1, 'LOGIN', 'User logged in', datetime(2025, 11, 20, 9, 0, 0)),
        (1, 'VERIFY_APPLICATION', 'Verified application #2', datetime(2025, 11, 20, 9, 15, 0)),
        (2, 'LOGIN', 'User logged in', datetime(2025, 11, 20, 10, 0, 0)),
        (2, 'APPROVE_APPLICATION', 'Approved application #3', datetime(2025, 11, 20, 10, 30, 0)),
    ]
    
    for log in logs:
        query = """
            INSERT INTO AuditLog (user_id, action, details, timestamp)
            VALUES (:user_id, :action, :details, :timestamp)
        """
        cursor.execute(query, {
            'user_id': log[0],
            'action': log[1],
            'details': log[2],
            'timestamp': log[3]
        })
    
    cursor.close()
    print("✓ Sample audit logs inserted")


def main():
    """Main setup function"""
    print("=" * 60)
    print("PASSPORT APPLICATION - DATABASE SETUP")
    print("=" * 60)
    
    try:
        # Connect to database
        print(f"\n1. Connecting to Oracle database...")
        print(f"   Host: {DB_HOST}:{DB_PORT}")
        print(f"   Service: {DB_SERVICE}")
        print(f"   User: {DB_USERNAME}")
        
        dsn = oracledb.makedsn(DB_HOST, DB_PORT, service_name=DB_SERVICE)
        connection = oracledb.connect(user=DB_USERNAME, password=DB_PASSWORD, dsn=dsn)
        
        print("   ✓ Connected successfully")
        
        # Execute schema script
        print("\n2. Creating database schema...")
        schema_path = os.path.join(os.path.dirname(__file__), 'database', 'schema.sql')
        schema_script = read_sql_file(schema_path)
        execute_sql_script(connection, schema_script)
        print("   ✓ Schema created successfully")
        
        # Execute mock data script
        print("\n3. Inserting mock data...")
        mock_data_path = os.path.join(os.path.dirname(__file__), 'database', 'mock_data.sql')
        mock_data_script = read_sql_file(mock_data_path)
        execute_sql_script(connection, mock_data_script)
        print("   ✓ Roles, users, and resident data inserted")
        
        # Insert encrypted applications
        print("\n4. Inserting sample applications with encrypted data...")
        insert_sample_applications(connection)
        
        # Insert audit logs
        print("\n5. Inserting sample audit logs...")
        insert_sample_audit_logs(connection)
        
        # Commit all changes
        connection.commit()
        
        print("\n" + "=" * 60)
        print("DATABASE SETUP COMPLETED SUCCESSFULLY!")
        print("=" * 60)
        print("\nTest accounts (all passwords: 'password123'):")
        print("  - xt_user (Verification Officer)")
        print("  - xd_user (Approval Officer)")
        print("  - lt_user (Archive Officer)")
        print("  - gs_user (Supervisor)")
        print("\nYou can now run the application: python app.py")
        print("=" * 60)
        
        connection.close()
        
    except oracledb.Error as e:
        error_obj, = e.args
        print(f"\n✗ Database Error: {error_obj.message}")
        print("\nPlease check:")
        print("  1. Oracle database is running")
        print("  2. Connection details in .env are correct")
        print("  3. User has necessary privileges")
        sys.exit(1)
        
    except Exception as e:
        print(f"\n✗ Error: {e}")
        import traceback
        traceback.print_exc()
        sys.exit(1)


if __name__ == '__main__':
    main()
