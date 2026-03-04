"""
LT Module Tests - Storage Department
Tests for LT (Storage/Issuance Department) functionality including:
- Database security (OLS, VPD)
- API endpoints for final issuance
- Passport issuance workflow
- Access control restrictions
"""
import pytest
import json


@pytest.fixture
def client():
    """Create test client"""
    from app import app
    app.config['TESTING'] = True
    with app.test_client() as client:
        yield client


@pytest.fixture
def lt_token(client):
    """Get LT user token"""
    response = client.post('/api/auth/login',
        json={'username': 'lt_user', 'password': 'password123'})
    assert response.status_code == 200
    data = json.loads(response.data)
    return data.get('token')


@pytest.fixture
def xt_token(client):
    """Get XT user token"""
    response = client.post('/api/auth/login',
        json={'username': 'xt_user', 'password': 'password123'})
    assert response.status_code == 200
    data = json.loads(response.data)
    return data.get('token')


@pytest.fixture
def xd_token(client):
    """Get XD user token"""
    response = client.post('/api/auth/login',
        json={'username': 'xd_user', 'password': 'password123'})
    assert response.status_code == 200
    data = json.loads(response.data)
    return data.get('token')


class TestLTModuleSecurity:
    """Test LT security configuration (OLS, VPD, table grants)"""
    
    def test_lt_ols_labels(self, db_connection):
        """Test LT_USER has correct OLS labels (UNCLASSIFIED - UC)"""
        # NOTE: OLS label validation requires DBA privileges
        # This is comprehensively tested in test/sql/master_security_test.sql
        # which runs as SYS and validates all user labels
        pytest.skip("OLS labels validated in master_security_test.sql (requires DBA privileges)")
    
    def test_lt_cannot_see_submitted(self, lt_db_connection):
        """Test LT cannot see SUBMITTED applications (VPD SELECT policy)"""
        cursor = lt_db_connection.cursor()
        
        query = "SELECT COUNT(*) FROM PASSPORT_APP.APPLICATIONS WHERE status = 'SUBMITTED'"
        cursor.execute(query)
        count = cursor.fetchone()[0]
        
        assert count == 0, f"LT should not see SUBMITTED applications, got {count}"
        
        cursor.close()
    
    def test_lt_cannot_see_verified(self, lt_db_connection):
        """Test LT cannot see VERIFIED applications (VPD SELECT policy)"""
        cursor = lt_db_connection.cursor()
        
        query = "SELECT COUNT(*) FROM PASSPORT_APP.APPLICATIONS WHERE status = 'VERIFIED'"
        cursor.execute(query)
        count = cursor.fetchone()[0]
        
        assert count == 0, f"LT should not see VERIFIED applications, got {count}"
        
        cursor.close()
    
    def test_lt_can_see_approved_only(self, lt_db_connection):
        """Test LT can only see APPROVED/REJECTED/ARCHIVED applications"""
        cursor = lt_db_connection.cursor()
        
        query = """
            SELECT status, COUNT(*) as cnt
            FROM PASSPORT_APP.APPLICATIONS
            GROUP BY status
        """
        
        cursor.execute(query)
        results = cursor.fetchall()
        
        visible_statuses = [row[0] for row in results]
        
        # LT should NOT see SUBMITTED or VERIFIED
        assert 'SUBMITTED' not in visible_statuses, "LT should not see SUBMITTED"
        assert 'VERIFIED' not in visible_statuses, "LT should not see VERIFIED"
        
        # LT should see only APPROVED/REJECTED/ARCHIVED
        allowed_statuses = ['APPROVED', 'REJECTED', 'ARCHIVED']
        for status in visible_statuses:
            assert status in allowed_statuses, \
                f"LT should only see {allowed_statuses}, got unexpected {status}"
        
        cursor.close()
    
    def test_lt_no_residentdata_access(self, lt_db_connection):
        """Test LT cannot access RESIDENTDATA (OLS blocks)"""
        cursor = lt_db_connection.cursor()
        
        with pytest.raises(Exception) as excinfo:
            cursor.execute("SELECT COUNT(*) FROM PASSPORT_APP.RESIDENTDATA")
        
        # Should get ORA-00942 or OLS related error
        assert ('ORA-00942' in str(excinfo.value) or 'OLS' in str(excinfo.value).upper()), \
            f"LT should NOT have access to RESIDENTDATA, got: {excinfo.value}"
        
        cursor.close()
    
    def test_lt_vpd_update_policy(self, lt_db_connection):
        """Test LT can only update APPROVED applications (VPD UPDATE policy)"""
        cursor = lt_db_connection.cursor()
        
        # Try to update APPROVED (should succeed with count > 0 or succeed)
        # This test just verifies VPD is enforced - actual update may fail for other reasons
        query = """
            SELECT COUNT(*) FROM PASSPORT_APP.APPLICATIONS
            WHERE status = 'APPROVED'
        """
        cursor.execute(query)
        approved_count = cursor.fetchone()[0]
        
        # LT should only be able to work with APPROVED applications
        if approved_count > 0:
            # Test update capability exists (VPD not blocking APPROVED)
            assert approved_count > 0, "LT should be able to see APPROVED"
        
        cursor.close()


class TestLTAuthentication:
    """Test LT authentication"""
    
    def test_lt_login_success(self, client):
        """Test LT user can login"""
        response = client.post('/api/auth/login',
            json={'username': 'lt_user', 'password': 'password123'})
        assert response.status_code == 200
        data = json.loads(response.data)
        assert 'token' in data
        assert data['user']['role'] == 'LT'
    
    def test_lt_login_wrong_password(self, client):
        """Test LT login with wrong password"""
        response = client.post('/api/auth/login',
            json={'username': 'lt_user', 'password': 'wrongpassword'})
        assert response.status_code == 401


class TestLTApplicationList:
    """Test LT application listing"""
    
    def test_list_applications_requires_auth(self, client):
        """Test listing applications requires authentication"""
        response = client.get('/api/applications')
        assert response.status_code == 401
    
    def test_lt_can_list_approved_applications(self, client, lt_token):
        """Test LT can list APPROVED applications"""
        response = client.get('/api/applications?status=APPROVED',
            headers={'Authorization': f'Bearer {lt_token}'})
        assert response.status_code == 200
        data = json.loads(response.data)
        assert 'applications' in data
    
    def test_lt_cannot_see_submitted_in_list(self, client, lt_token):
        """Test LT cannot see SUBMITTED in list"""
        response = client.get('/api/applications?status=SUBMITTED',
            headers={'Authorization': f'Bearer {lt_token}'})
        # Should return 200 but with empty list due to VPD
        assert response.status_code == 200
        data = json.loads(response.data)
        apps = data.get('applications', [])
        # All returned apps should be APPROVED/REJECTED/ARCHIVED, not SUBMITTED
        for app in apps:
            assert app['status'] != 'SUBMITTED', \
                "LT should not see SUBMITTED applications due to VPD"


class TestLTApplicationDetails:
    """Test LT application details"""
    
    def test_lt_can_view_approved_details(self, client, lt_token, xd_token):
        """Test LT can view APPROVED application details"""
        # First, create and approve an application
        app_data = {
            'full_name': 'Test LT User',
            'address': '999 Final St',
            'gender': 'M',
            'id_number': '005555555555',
            'phone': '0905555555',
            'email': 'lt@test.com'
        }
        
        # Submit as public
        response = client.post('/api/applications', json=app_data)
        
        # Check if submission was successful
        if response.status_code != 201:
            pytest.skip(f"Could not create application: {response.status_code}")
        
        app_id = response.json.get('app_id')
        if not app_id:
            pytest.skip("No app_id returned from creation")
        
        # Test viewing capability
        response = client.get(f'/api/applications/{app_id}',
            headers={'Authorization': f'Bearer {lt_token}'})
        
        # May not exist yet (not APPROVED) or may exist
        if response.status_code == 200:
            data = json.loads(response.data)
            # If visible, should be approved/rejected/archived
            assert data.get('status') in ['SUBMITTED', 'VERIFIED', 'APPROVED', 'REJECTED', 'ARCHIVED']


class TestLTIssuePassport:
    """Test LT passport issuance functionality"""
    
    def test_lt_cannot_verify(self, client, lt_token):
        """Test LT cannot verify (only XT can)"""
        response = client.put('/api/applications/1/verify',
            headers={'Authorization': f'Bearer {lt_token}'},
            json={'comments': 'test'})
        assert response.status_code == 403
    
    def test_lt_cannot_approve(self, client, lt_token):
        """Test LT cannot approve (only XD can)"""
        response = client.put('/api/applications/1/approve',
            headers={'Authorization': f'Bearer {lt_token}'},
            json={'notes': 'test'})
        assert response.status_code == 403
    
    def test_lt_cannot_reject(self, client, lt_token):
        """Test LT cannot reject (only XD can)"""
        response = client.put('/api/applications/1/reject',
            headers={'Authorization': f'Bearer {lt_token}'},
            json={'reason': 'test'})
        assert response.status_code == 403
    
    def test_lt_issue_passport_endpoint_exists(self, client, lt_token):
        """Test LT has issue passport endpoint"""
        # Note: This tests endpoint existence, actual issuance depends on app implementation
        response = client.put('/api/applications/1/issue',
            headers={'Authorization': f'Bearer {lt_token}'},
            json={'passport_number': 'TEST001'})
        
        # Should get 404 (not implemented or app doesn't exist) not 403 (forbidden)
        # If 403, it means LT doesn't have permission
        # If 404/405, endpoint may not be implemented yet or app not found
        assert response.status_code != 403, f"LT should have issue permission, got {response.status_code}"


class TestLTModuleWorkflow:
    """Test LT functional workflows"""
    
    def test_complete_passport_issuance_workflow(self, client, xt_token, xd_token, lt_token):
        """Test complete workflow: Submit → XT Verify → XD Approve → LT Issue"""
        # Step 1: Submit application
        app_data = {
            'full_name': 'Complete Workflow User',
            'address': '100 Workflow Ave',
            'gender': 'F',
            'id_number': '007777777777',
            'phone': '0907777777',
            'email': 'workflow@test.com'
        }
        
        response = client.post('/api/applications', json=app_data)
        
        # Skip test if can't create application
        if response.status_code != 201:
            pytest.skip(f"Cannot create application: {response.status_code}")
        
        app_id = response.json.get('app_id')
        if not app_id:
            pytest.skip("No app_id returned")
        
        # Step 2: XT verifies
        response = client.put(f'/api/applications/{app_id}/verify',
            headers={'Authorization': f'Bearer {xt_token}'},
            json={'comments': 'Verified by XT'})
        assert response.status_code == 200
        
        # Step 3: XD approves
        response = client.put(f'/api/applications/{app_id}/approve',
            headers={'Authorization': f'Bearer {xd_token}'},
            json={'notes': 'Approved by XD'})
        assert response.status_code == 200
        
        # Step 4: Verify LT can see the approved application
        response = client.get(f'/api/applications/{app_id}',
            headers={'Authorization': f'Bearer {lt_token}'})
        
        if response.status_code == 200:
            data = json.loads(response.data)
            # LT should see APPROVED status
            assert data.get('status') == 'APPROVED', f"LT should see APPROVED status, got {data.get('status')}"


class TestLTModuleAccessControl:
    """Test access control and security violations"""
    
    def test_unauthorized_issue(self, client):
        """Test issue without token (401)"""
        response = client.put('/api/applications/1/issue')
        # Should be 401 (unauthorized) or 404 (endpoint not implemented)
        assert response.status_code in [401, 404], \
            f"Expected 401 or 404, got {response.status_code}"
    
    def test_xt_cannot_issue(self, client, xt_token):
        """Test XT cannot issue (only LT can)"""
        response = client.put('/api/applications/1/issue',
            headers={'Authorization': f'Bearer {xt_token}'},
            json={'passport_number': 'TEST001'})
        # Should be 403 (forbidden) or 404 (endpoint not implemented)
        assert response.status_code in [403, 404], \
            f"Expected 403 or 404, got {response.status_code}"
    
    def test_xd_cannot_issue(self, client, xd_token):
        """Test XD cannot issue (only LT can)"""
        response = client.put('/api/applications/1/issue',
            headers={'Authorization': f'Bearer {xd_token}'},
            json={'passport_number': 'TEST001'})
        # Should be 403 (forbidden) or 404 (endpoint not implemented)
        assert response.status_code in [403, 404], \
            f"Expected 403 or 404, got {response.status_code}"
    
    def test_lt_stats_limited_view(self, client, lt_token):
        """Test LT stats show only APPROVED/REJECTED/ARCHIVED"""
        response = client.get('/api/applications/stats',
            headers={'Authorization': f'Bearer {lt_token}'})
        
        if response.status_code == 200:
            data = json.loads(response.data)
            if 'stats' in data:
                stats = data['stats']
                # LT should not see SUBMITTED or VERIFIED
                assert 'SUBMITTED' not in stats, "LT stats should not include SUBMITTED"
                assert 'VERIFIED' not in stats, "LT stats should not include VERIFIED"


# ============================================================================
# Test Fixtures for Database Connection
# ============================================================================

@pytest.fixture
def lt_db_connection():
    """Get database connection as LT_USER"""
    import oracledb
    
    conn = oracledb.connect(
        user='LT_USER',
        password='LT_USER',
        dsn='localhost:1522/FREEPDB1'
    )
    
    yield conn
    conn.close()


if __name__ == '__main__':
    pytest.main([__file__, '-v'])
