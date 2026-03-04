"""
Pytest configuration and shared fixtures for Passport Application tests
"""

import pytest
import oracledb
import os
from dotenv import load_dotenv

# Load environment variables
load_dotenv()


@pytest.fixture(scope="session")
def db_config():
    """
    Database configuration fixture
    Provides database connection parameters from environment variables
    """
    return {
        'host': os.getenv('DB_HOST', 'localhost'),
        'port': os.getenv('DB_PORT', '1521'),
        'service': os.getenv('DB_SERVICE', 'FREEPDB1'),
        'username': os.getenv('DB_USERNAME', 'passport_app'),
        'password': os.getenv('DB_PASSWORD', 'Pass1234')
    }


@pytest.fixture(scope="session")
def db_connection(db_config):
    """
    Database connection fixture
    Creates a single database connection for the entire test session
    Automatically closes the connection after all tests complete
    """
    dsn = oracledb.makedsn(
        db_config['host'],
        db_config['port'],
        service_name=db_config['service']
    )
    
    connection = oracledb.connect(
        user=db_config['username'],
        password=db_config['password'],
        dsn=dsn
    )
    
    yield connection
    
    # Cleanup: close connection after all tests
    connection.close()


@pytest.fixture(scope="function")
def db_cursor(db_connection):
    """
    Database cursor fixture
    Provides a fresh cursor for each test function
    Automatically closes cursor after test completes
    """
    cursor = db_connection.cursor()
    yield cursor
    cursor.close()


@pytest.fixture(scope="session")
def expected_tables():
    """
    Fixture providing list of expected database tables
    """
    return ['ROLES', 'USERS', 'RESIDENTDATA', 'APPLICATIONS', 'AUDITLOG']


@pytest.fixture(scope="session")
def expected_roles():
    """
    Fixture providing expected role data
    """
    return [
        {'role_id': 1, 'name': 'XT'},
        {'role_id': 2, 'name': 'XD'},
        {'role_id': 3, 'name': 'LT'},
        {'role_id': 4, 'name': 'GS'}
    ]


@pytest.fixture(scope="session")
def expected_users():
    """
    Fixture providing expected test user data
    """
    return [
        {'username': 'xt_user', 'role_id': 1},
        {'username': 'xd_user', 'role_id': 2},
        {'username': 'lt_user', 'role_id': 3},
        {'username': 'gs_user', 'role_id': 4}
    ]


@pytest.fixture(scope="session")
def table_schemas():
    """
    Fixture providing expected table schemas
    Maps table name to expected columns and their types
    """
    return {
        'ROLES': {
            'ROLE_ID': 'NUMBER',
            'NAME': 'VARCHAR2'
        },
        'USERS': {
            'USER_ID': 'NUMBER',
            'USERNAME': 'VARCHAR2',
            'PASSWORD_HASH': 'VARCHAR2',
            'ROLE_ID': 'NUMBER',
            'CREATED_AT': 'TIMESTAMP(6)'
        },
        'RESIDENTDATA': {
            'ID_NUMBER': 'VARCHAR2',
            'FULL_NAME': 'VARCHAR2',
            'ADDRESS': 'VARCHAR2',
            'GENDER': 'VARCHAR2'
        },
        'APPLICATIONS': {
            'APP_ID': 'NUMBER',
            'FULL_NAME': 'VARCHAR2',
            'ADDRESS': 'VARCHAR2',
            'GENDER': 'VARCHAR2',
            'ID_NUMBER': 'VARCHAR2',
            'PHONE': 'VARCHAR2',
            'EMAIL': 'VARCHAR2',
            'STATUS': 'VARCHAR2',
            'SUBMITTED_AT': 'DATE',
            'VERIFIED_BY': 'NUMBER',
            'VERIFIED_AT': 'DATE',
            'APPROVED_BY': 'NUMBER',
            'APPROVED_AT': 'DATE',
            'REJECTION_REASON': 'VARCHAR2'
        },
        'AUDITLOG': {
            'LOG_ID': 'NUMBER',
            'USER_ID': 'NUMBER',
            'ACTION': 'VARCHAR2',
            'TIMESTAMP': 'TIMESTAMP(6)',
            'DETAILS': 'VARCHAR2',
            'IP_ADDRESS': 'VARCHAR2'
        }
    }
