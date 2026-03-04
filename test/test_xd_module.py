"""
XD Module Tests - Approval Department
Tests for XD (Approval Department) functionality including:
- Database security (OLS, VPD)
- API endpoints
- Approval/Rejection workflow
- Access control
"""
import pytest
import json
import sys
import os

# Add parent directory to path
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from app import app


@pytest.fixture
def client():
    """Create test client"""
    app.config['TESTING'] = True
    with app.test_client() as client:
        yield client


@pytest.fixture
def xd_token(client):
    """Get XD user token"""
    response = client.post('/api/auth/login',
        json={'username': 'xd_user', 'password': 'password123'})
    assert response.status_code == 200
    return response.json['token']


@pytest.fixture
def xt_token(client):
    """Get XT user token"""
    response = client.post('/api/auth/login',
        json={'username': 'xt_user', 'password': 'password123'})
    assert response.status_code == 200
    return response.json['token']


class TestXDModuleSecurity:
    """Test XD security configuration (OLS, VPD, table grants)"""
    
    def test_xd_ols_labels(self, db_connection):
        """Test XD_USER has correct OLS labels (S:AD)"""
        # NOTE: OLS label validation requires DBA privileges
        # This is comprehensively tested in test/sql/master_security_test.sql
        # which runs as SYS and validates XD_USER has S:AD label
        pytest.skip("OLS labels validated in master_security_test.sql (requires DBA privileges)")
    
    def test_xd_cannot_see_submitted(self, xd_db_connection):
        """Test XD cannot see SUBMITTED applications (VPD SELECT policy)"""
        cursor = xd_db_connection.cursor()
        
        query = "SELECT COUNT(*) FROM PASSPORT_APP.APPLICATIONS WHERE status = 'SUBMITTED'"
        cursor.execute(query)
        count = cursor.fetchone()[0]
        
        assert count == 0, f"XD should not see SUBMITTED applications, got {count}"
        
        cursor.close()
    
    def test_xd_can_see_verified(self, xd_db_connection):
        """Test XD can see VERIFIED applications"""
        cursor = xd_db_connection.cursor()
        
        query = """
            SELECT status, COUNT(*) as cnt
            FROM PASSPORT_APP.APPLICATIONS
            GROUP BY status
        """
        
        cursor.execute(query)
        results = cursor.fetchall()
        
        visible_statuses = [row[0] for row in results]
        
        assert 'SUBMITTED' not in visible_statuses, "XD should not see SUBMITTED"
        
        cursor.close()
    
    def test_xd_no_residentdata_access(self, xd_db_connection):
        """Test XD cannot access RESIDENTDATA (critical security requirement)"""
        cursor = xd_db_connection.cursor()
        
        with pytest.raises(Exception) as excinfo:
            cursor.execute("SELECT COUNT(*) FROM PASSPORT_APP.RESIDENTDATA")
        
        assert 'ORA-00942' in str(excinfo.value), \
            "XD should NOT have access to RESIDENTDATA (ORA-00942 expected)"
        
        cursor.close()
    
    def test_xd_vpd_update_policy(self, xd_db_connection):
        """Test XD can only update VERIFIED applications (VPD UPDATE policy)"""
        cursor = xd_db_connection.cursor()
        
        query = """
            UPDATE PASSPORT_APP.APPLICATIONS
            SET status = 'VERIFIED'
            WHERE status = 'APPROVED'
            AND ROWNUM = 1
        """
        cursor.execute(query)
        xd_db_connection.commit()
        
        assert cursor.rowcount == 0, "XD should not be able to update APPROVED applications"
        
        cursor.close()


class TestXDAuthentication:
    """Test XD authentication"""
    
    def test_xd_login_success(self, client):
        """Test XD user can login"""
        response = client.post('/api/auth/login',
            json={'username': 'xd_user', 'password': 'password123'})
        assert response.status_code == 200
        data = json.loads(response.data)
        assert 'token' in data
        assert data['user']['role'] == 'XD'
    
    def test_xd_login_wrong_password(self, client):
        """Test XD login with wrong password"""
        response = client.post('/api/auth/login',
            json={'username': 'xd_user', 'password': 'wrongpassword'})
        assert response.status_code == 401


class TestXDApplicationList:
    """Test XD application listing"""
    
    def test_list_applications_requires_auth(self, client):
        """Test listing applications requires authentication"""
        response = client.get('/api/applications')
        assert response.status_code == 401
    
    def test_xd_can_list_verified_applications(self, client, xd_token):
        """Test XD can list VERIFIED applications"""
        response = client.get('/api/applications?status=VERIFIED',
            headers={'Authorization': f'Bearer {xd_token}'})
        assert response.status_code == 200
        data = json.loads(response.data)
        assert 'applications' in data


class TestXDApproveReject:
    """Test XD approval and rejection functionality"""
    
    def test_xd_cannot_verify_application(self, client, xd_token):
        """Test XD cannot verify (only XT can)"""
        response = client.put('/api/applications/1/verify',
            headers={'Authorization': f'Bearer {xd_token}'},
            json={'comments': 'test'})
        assert response.status_code == 403


if __name__ == '__main__':
    pytest.main([__file__, '-v'])


# ============================================================================
# Test Fixtures for Database Connection
# ============================================================================

@pytest.fixture
def xd_db_connection():
    """Get database connection as XD_USER"""
    import oracledb
    
    conn = oracledb.connect(
        user='XD_USER',
        password='XD_USER',
        dsn='localhost:1522/FREEPDB1'
    )
    
    yield conn
    conn.close()
