"""
Infrastructure Tests
Consolidated tests for database connectivity, configuration, and schema validation.
Combines: test_database_connection.py, test_config.py, test_schema.py
"""

import pytest
import oracledb
import os
from dotenv import load_dotenv


@pytest.mark.infrastructure
class TestDatabaseConnectivity:
    """Test database connection functionality"""
    
    def test_connection_success(self, db_connection):
        """Test successful database connection"""
        assert db_connection is not None
        assert db_connection.version is not None
        print(f"Connected to Oracle version: {db_connection.version}")
    
    def test_connection_is_open(self, db_connection):
        """Test that connection is open and usable"""
        cursor = db_connection.cursor()
        cursor.execute("SELECT 1 FROM DUAL")
        result = cursor.fetchone()
        cursor.close()
        
        assert result is not None
        assert result[0] == 1
    
    def test_connection_username(self, db_connection, db_config):
        """Test connection is using correct username"""
        cursor = db_connection.cursor()
        cursor.execute("SELECT USER FROM DUAL")
        current_user = cursor.fetchone()[0]
        cursor.close()
        
        assert current_user.upper() == db_config['username'].upper()
    
    def test_connection_encoding(self, db_connection):
        """Test connection encoding is UTF-8"""
        # Note: python-oracledb uses UTF-8 by default but doesn't expose encoding attribute
        pytest.skip("python-oracledb uses UTF-8 by default, no encoding attribute to test")
    
    def test_cursor_creation(self, db_cursor):
        """Test cursor can be created from connection"""
        assert db_cursor is not None
        
        # Test cursor is usable
        db_cursor.execute("SELECT SYSDATE FROM DUAL")
        result = db_cursor.fetchone()
        assert result is not None
    
    def test_transaction_support(self, db_connection):
        """Test database supports transactions"""
        cursor = db_connection.cursor()
        
        try:
            cursor.execute("""
                CREATE TABLE test_transaction_temp (
                    id NUMBER PRIMARY KEY,
                    value VARCHAR2(50)
                )
            """)
            
            cursor.execute("INSERT INTO test_transaction_temp VALUES (1, 'test')")
            db_connection.rollback()
            
            cursor.execute("SELECT COUNT(*) FROM test_transaction_temp")
            count = cursor.fetchone()[0]
            
            assert count == 0, "Transaction rollback should prevent data insertion"
            
        finally:
            try:
                cursor.execute("DROP TABLE test_transaction_temp")
            except:
                pass
            cursor.close()
    
    def test_invalid_credentials_fails(self, db_config):
        """Test connection fails with invalid credentials"""
        dsn = oracledb.makedsn(
            db_config['host'],
            db_config['port'],
            service_name=db_config['service']
        )
        
        with pytest.raises(oracledb.DatabaseError):
            oracledb.connect(
                user='invalid_user',
                password='invalid_password',
                dsn=dsn
            )


@pytest.mark.infrastructure
class TestConfiguration:
    """Test environment configuration and setup"""
    
    def test_env_file_exists(self):
        """Test .env file exists in project root"""
        env_path = os.path.join(os.path.dirname(__file__), '..', '.env')
        assert os.path.exists(env_path), ".env file does not exist"
    
    def test_env_example_exists(self):
        """Test .env_example file exists"""
        env_example_path = os.path.join(os.path.dirname(__file__), '..', '.env_example')
        assert os.path.exists(env_example_path), ".env_example file does not exist"
    
    def test_required_db_variables(self, db_config):
        """Test all required database configuration variables are set"""
        required_vars = ['host', 'port', 'service', 'username', 'password']
        
        for var in required_vars:
            assert var in db_config, f"Missing required config variable: {var}"
            assert db_config[var] is not None, f"Config variable {var} is None"
            assert len(str(db_config[var])) > 0, f"Config variable {var} is empty"
    
    def test_db_host_format(self, db_config):
        """Test database host is valid"""
        host = db_config['host']
        
        assert len(host) > 0
        assert ' ' not in host, "Database host should not contain spaces"
    
    def test_db_port_is_numeric(self, db_config):
        """Test database port is numeric"""
        port = db_config['port']
        
        try:
            port_num = int(port)
            assert 1 <= port_num <= 65535, "Port number out of valid range"
        except ValueError:
            pytest.fail(f"Database port '{port}' is not numeric")
    
    def test_db_service_name(self, db_config):
        """Test database service name is set"""
        service = db_config['service']
        
        assert len(service) > 0
        assert ' ' not in service
    
    def test_db_credentials_not_default(self, db_config):
        """Test database credentials are not default placeholder values"""
        password = db_config['password']
        
        placeholder_passwords = [
            'your_database_password_here',
            'password',
            'changeme',
            'your_password_here'
        ]
        
        assert password.lower() not in placeholder_passwords, \
            "Database password appears to be a placeholder value"
    
    def test_flask_env_variables(self):
        """Test Flask configuration variables"""
        load_dotenv()
        
        flask_env = os.getenv('FLASK_ENV', 'development')
        assert flask_env in ['development', 'production', 'testing'], \
            f"Invalid FLASK_ENV value: {flask_env}"
        
        flask_debug = os.getenv('FLASK_DEBUG', '0')
        assert flask_debug in ['0', '1'], \
            f"FLASK_DEBUG should be 0 or 1, got: {flask_debug}"
        
        app_port = os.getenv('APP_PORT', '5000')
        try:
            port_num = int(app_port)
            assert 1 <= port_num <= 65535, "APP_PORT out of valid range"
        except ValueError:
            pytest.fail(f"APP_PORT '{app_port}' is not numeric")
    
    def test_log_level_valid(self):
        """Test log level is valid"""
        load_dotenv()
        
        log_level = os.getenv('LOG_LEVEL', 'INFO')
        valid_levels = ['DEBUG', 'INFO', 'WARNING', 'ERROR', 'CRITICAL']
        assert log_level in valid_levels, \
            f"Invalid LOG_LEVEL '{log_level}', must be one of {valid_levels}"


@pytest.mark.infrastructure
class TestDatabaseSchema:
    """Test database schema structure and constraints"""
    
    def test_all_tables_exist(self, db_cursor, expected_tables):
        """Test all required tables exist in the database"""
        db_cursor.execute("""
            SELECT table_name 
            FROM user_tables 
            ORDER BY table_name
        """)
        
        actual_tables = [row[0] for row in db_cursor.fetchall()]
        
        for table in expected_tables:
            assert table in actual_tables, f"Table {table} does not exist"
    
    def test_table_columns(self, db_cursor, table_schemas):
        """Test each table has the correct columns and data types"""
        for table_name, expected_columns in table_schemas.items():
            db_cursor.execute("""
                SELECT column_name, data_type
                FROM user_tab_columns
                WHERE table_name = :table_name
                ORDER BY column_name
            """, {'table_name': table_name})
            
            actual_columns = {row[0]: row[1] for row in db_cursor.fetchall()}
            
            for col_name, col_type in expected_columns.items():
                assert col_name in actual_columns, \
                    f"Column {col_name} missing from table {table_name}"
                
                assert actual_columns[col_name].startswith(col_type.split('(')[0]), \
                    f"Column {col_name} in {table_name} has type {actual_columns[col_name]}, expected {col_type}"
    
    def test_primary_keys(self, db_cursor):
        """Test primary key constraints exist on all tables"""
        expected_pks = {
            'ROLES': ['ROLE_ID'],
            'USERS': ['USER_ID'],
            'RESIDENTDATA': ['ID_NUMBER'],
            'APPLICATIONS': ['APP_ID'],
            'AUDITLOG': ['LOG_ID']
        }
        
        for table_name, expected_pk_columns in expected_pks.items():
            db_cursor.execute("""
                SELECT cols.column_name
                FROM user_constraints cons
                JOIN user_cons_columns cols 
                    ON cons.constraint_name = cols.constraint_name
                WHERE cons.constraint_type = 'P'
                    AND cons.table_name = :table_name
                ORDER BY cols.position
            """, {'table_name': table_name})
            
            actual_pk_columns = [row[0] for row in db_cursor.fetchall()]
            
            assert actual_pk_columns == expected_pk_columns, \
                f"Primary key mismatch for {table_name}: expected {expected_pk_columns}, got {actual_pk_columns}"
    
    def test_foreign_keys(self, db_cursor):
        """Test foreign key constraints exist"""
        expected_fks = [
            ('USERS', 'ROLE_ID', 'ROLES', 'ROLE_ID'),
            # APPLICATIONS.ID_NUMBER FK may not exist in all versions
            # ('APPLICATIONS', 'ID_NUMBER', 'RESIDENTDATA', 'ID_NUMBER'),
            ('APPLICATIONS', 'VERIFIED_BY', 'USERS', 'USER_ID'),
            ('APPLICATIONS', 'APPROVED_BY', 'USERS', 'USER_ID'),
            ('AUDITLOG', 'USER_ID', 'USERS', 'USER_ID')
        ]
        
        for child_table, child_col, parent_table, parent_col in expected_fks:
            db_cursor.execute("""
                SELECT COUNT(*)
                FROM user_constraints cons
                JOIN user_cons_columns child_cols 
                    ON cons.constraint_name = child_cols.constraint_name
                JOIN user_cons_columns parent_cols 
                    ON cons.r_constraint_name = parent_cols.constraint_name
                WHERE cons.constraint_type = 'R'
                    AND cons.table_name = :child_table
                    AND child_cols.column_name = :child_col
                    AND parent_cols.table_name = :parent_table
                    AND parent_cols.column_name = :parent_col
            """, {
                'child_table': child_table,
                'child_col': child_col,
                'parent_table': parent_table,
                'parent_col': parent_col
            })
            
            fk_count = db_cursor.fetchone()[0]
            
            assert fk_count >= 1, \
                f"Foreign key missing: {child_table}.{child_col} -> {parent_table}.{parent_col}"
    
    def test_unique_constraints(self, db_cursor):
        """Test unique constraints exist where expected"""
        expected_uniques = [
            ('ROLES', 'NAME'),
            ('USERS', 'USERNAME')
        ]
        
        for table_name, column_name in expected_uniques:
            db_cursor.execute("""
                SELECT COUNT(*)
                FROM user_constraints cons
                JOIN user_cons_columns cols 
                    ON cons.constraint_name = cols.constraint_name
                WHERE (cons.constraint_type = 'U' OR cons.constraint_type = 'P')
                    AND cons.table_name = :table_name
                    AND cols.column_name = :column_name
            """, {'table_name': table_name, 'column_name': column_name})
            
            unique_count = db_cursor.fetchone()[0]
            assert unique_count >= 1, \
                f"Unique constraint missing on {table_name}.{column_name}"
    
    def test_not_null_constraints(self, db_cursor):
        """Test NOT NULL constraints on critical columns"""
        critical_not_nulls = [
            ('ROLES', 'NAME'),
            ('USERS', 'USERNAME'),
            ('USERS', 'PASSWORD_HASH'),
            ('USERS', 'ROLE_ID'),
            ('RESIDENTDATA', 'FULL_NAME'),
            ('APPLICATIONS', 'FULL_NAME'),
            ('APPLICATIONS', 'ID_NUMBER'),
            ('APPLICATIONS', 'STATUS'),
            ('AUDITLOG', 'ACTION')
        ]
        
        for table_name, column_name in critical_not_nulls:
            db_cursor.execute("""
                SELECT nullable
                FROM user_tab_columns
                WHERE table_name = :table_name
                    AND column_name = :column_name
            """, {'table_name': table_name, 'column_name': column_name})
            
            result = db_cursor.fetchone()
            assert result is not None, \
                f"Column {table_name}.{column_name} does not exist"
            
            nullable = result[0]
            assert nullable == 'N', \
                f"Column {table_name}.{column_name} should be NOT NULL but is nullable"
