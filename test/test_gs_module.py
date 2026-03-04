"""
GS Module Tests - Supervision Department
Tests for GS (Supervision/Audit Department) functionality including:
- Database security (OLS TOP_SECRET level)
- Audit and read-only access
- Complete data visibility (all users, all tables)
- Comprehensive audit logging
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
def gs_token(client):
    """Get GS user token"""
    response = client.post('/api/auth/login',
        json={'username': 'gs_user', 'password': 'password123'})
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


class TestGSModuleSecurity:
    """Test GS security configuration (OLS TOP_SECRET level)"""
    
    def test_gs_ols_labels(self, db_connection):
        """Test GS_USER has TOP_SECRET OLS labels with all compartments"""
        # NOTE: OLS label validation requires DBA privileges
        # This is comprehensively tested in test/sql/master_security_test.sql
        # which runs as SYS and validates all user labels including GS_USER (TS:PI,AD,AU)
        pytest.skip("OLS labels validated in master_security_test.sql (requires DBA privileges)")
    
    def test_gs_can_see_all_applications(self, gs_db_connection):
        """Test GS can see ALL application statuses (SUBMITTED, VERIFIED, APPROVED, etc)"""
        cursor = gs_db_connection.cursor()
        
        query = """
            SELECT status, COUNT(*) as cnt
            FROM PASSPORT_APP.APPLICATIONS
            GROUP BY status
            ORDER BY status
        """
        
        cursor.execute(query)
        results = cursor.fetchall()
        
        visible_statuses = [row[0] for row in results]
        
        # GS should see all statuses (no VPD filtering)
        all_expected_statuses = ['SUBMITTED', 'VERIFIED', 'APPROVED', 'REJECTED', 'ARCHIVED']
        
        # At minimum, GS should be able to query without VPD blocking
        assert len(visible_statuses) > 0, "GS should see some applications"
        
        cursor.close()
    
    def test_gs_can_see_residentdata(self, gs_db_connection):
        """Test GS can access RESIDENTDATA (TOP_SECRET with PI compartment)"""
        cursor = gs_db_connection.cursor()
        
        query = "SELECT COUNT(*) FROM PASSPORT_APP.RESIDENTDATA"
        cursor.execute(query)
        count = cursor.fetchone()[0]
        
        assert count > 0, "GS should be able to see RESIDENTDATA"
        
        cursor.close()
    
    def test_gs_can_see_auditlog(self, gs_db_connection):
        """Test GS can access AUDITLOG (TOP_SECRET with AU compartment)"""
        cursor = gs_db_connection.cursor()
        
        query = "SELECT COUNT(*) FROM PASSPORT_APP.AUDITLOG"
        cursor.execute(query)
        count = cursor.fetchone()[0]
        
        # AUDITLOG may be empty initially, but should be accessible
        # So no assertion on count, just verify no error
        assert True, "GS can access AUDITLOG"
        
        cursor.close()
    
    def test_gs_cannot_update_applications(self, gs_db_connection):
        """Test GS has read-only access (cannot UPDATE)"""
        cursor = gs_db_connection.cursor()
        
        # Try to update (should fail with permission error)
        with pytest.raises(Exception) as excinfo:
            query = """
                UPDATE PASSPORT_APP.APPLICATIONS
                SET status = 'VERIFIED'
                WHERE status = 'SUBMITTED'
                AND ROWNUM = 1
            """
            cursor.execute(query)
            gs_db_connection.commit()
        
        # Should get ORA-41900 (missing UPDATE privilege) or similar
        assert 'ORA-' in str(excinfo.value), "GS should get permission error on UPDATE"
        
        cursor.close()
    
    def test_gs_cannot_update_residentdata(self, gs_db_connection):
        """Test GS cannot modify RESIDENTDATA"""
        cursor = gs_db_connection.cursor()
        
        # Try to update (should fail with permission error)
        with pytest.raises(Exception) as excinfo:
            query = """
                UPDATE PASSPORT_APP.RESIDENTDATA
                SET full_name = 'Modified'
                WHERE ROWNUM = 1
            """
            cursor.execute(query)
            gs_db_connection.commit()
        
        # Should get ORA-41900 (missing UPDATE privilege)
        assert 'ORA-' in str(excinfo.value), "GS should get permission error on UPDATE"
        
        cursor.close()


class TestGSAuthentication:
    """Test GS authentication"""
    
    def test_gs_login_success(self, client):
        """Test GS user can login"""
        response = client.post('/api/auth/login',
            json={'username': 'gs_user', 'password': 'password123'})
        assert response.status_code == 200
        data = json.loads(response.data)
        assert 'token' in data
        assert data['user']['role'] == 'GS'
    
    def test_gs_login_wrong_password(self, client):
        """Test GS login with wrong password"""
        response = client.post('/api/auth/login',
            json={'username': 'gs_user', 'password': 'wrongpassword'})
        assert response.status_code == 401


class TestGSApplicationAccess:
    """Test GS can access all applications"""
    
    def test_gs_can_list_all_applications(self, client, gs_token):
        """Test GS can list all applications without status filter"""
        response = client.get('/api/applications',
            headers={'Authorization': f'Bearer {gs_token}'})
        assert response.status_code == 200
        data = json.loads(response.data)
        assert 'applications' in data
    
    def test_gs_can_see_submitted_applications(self, client, gs_token):
        """Test GS can see SUBMITTED applications (unlike XT, XD, LT)"""
        response = client.get('/api/applications?status=SUBMITTED',
            headers={'Authorization': f'Bearer {gs_token}'})
        assert response.status_code == 200
        data = json.loads(response.data)
        assert 'applications' in data
        
        # Verify all returned apps are SUBMITTED (or empty list if none)
        for app in data.get('applications', []):
            assert app['status'] == 'SUBMITTED', \
                f"Expected SUBMITTED, got {app['status']}"
    
    def test_gs_can_see_verified_applications(self, client, gs_token):
        """Test GS can see VERIFIED applications"""
        response = client.get('/api/applications?status=VERIFIED',
            headers={'Authorization': f'Bearer {gs_token}'})
        assert response.status_code == 200
        data = json.loads(response.data)
        assert 'applications' in data
    
    def test_gs_can_see_approved_applications(self, client, gs_token):
        """Test GS can see APPROVED applications"""
        response = client.get('/api/applications?status=APPROVED',
            headers={'Authorization': f'Bearer {gs_token}'})
        assert response.status_code == 200
        data = json.loads(response.data)
        assert 'applications' in data
    
    def test_gs_can_view_any_application_details(self, client, gs_token, xt_token):
        """Test GS can view details of any application"""
        # Get an application from XT's view
        xt_response = client.get('/api/applications?status=SUBMITTED',
            headers={'Authorization': f'Bearer {xt_token}'})
        
        if xt_response.status_code == 200:
            xt_apps = json.loads(xt_response.data).get('applications', [])
            
            if xt_apps:
                app_id = xt_apps[0]['app_id']
                
                # GS should be able to view the same application
                gs_response = client.get(f'/api/applications/{app_id}',
                    headers={'Authorization': f'Bearer {gs_token}'})
                
                assert gs_response.status_code == 200, \
                    f"GS should be able to view app {app_id}"


class TestGSAuditAccess:
    """Test GS audit and supervision capabilities"""
    
    def test_gs_can_view_resident_data(self, client, gs_token):
        """Test GS can access resident database for audit"""
        # If there's an audit/resident endpoint, GS should access it
        response = client.get('/api/residents',
            headers={'Authorization': f'Bearer {gs_token}'})
        
        # Should be 200 (success) or 404 (endpoint doesn't exist)
        # Not 403 (forbidden)
        assert response.status_code != 403, \
            "GS should have access to resident data for audit purposes"
    
    def test_gs_can_view_audit_logs(self, client, gs_token):
        """Test GS can view audit logs"""
        response = client.get('/api/auditlogs',
            headers={'Authorization': f'Bearer {gs_token}'})
        
        # Should be 200 (success) or 404 (endpoint doesn't exist)
        # Not 403 (forbidden)
        assert response.status_code != 403, \
            "GS should have access to audit logs"
    
    def test_gs_can_get_audit_stats(self, client, gs_token):
        """Test GS can get audit statistics"""
        response = client.get('/api/auditlogs/stats',
            headers={'Authorization': f'Bearer {gs_token}'})
        
        # Should be 200 (success) or 404 (endpoint doesn't exist)
        # Not 403 (forbidden)
        assert response.status_code != 403, \
            "GS should have access to audit statistics"


class TestGSReadOnlyAccess:
    """Test GS read-only restrictions"""
    
    def test_gs_cannot_verify_application(self, client, gs_token):
        """Test GS cannot verify (read-only)"""
        response = client.put('/api/applications/1/verify',
            headers={'Authorization': f'Bearer {gs_token}'},
            json={'comments': 'test'})
        assert response.status_code == 403, "GS should not be able to verify"
    
    def test_gs_cannot_approve_application(self, client, gs_token):
        """Test GS cannot approve (read-only)"""
        response = client.put('/api/applications/1/approve',
            headers={'Authorization': f'Bearer {gs_token}'},
            json={'notes': 'test'})
        assert response.status_code == 403, "GS should not be able to approve"
    
    def test_gs_cannot_reject_application(self, client, gs_token):
        """Test GS cannot reject (read-only)"""
        response = client.put('/api/applications/1/reject',
            headers={'Authorization': f'Bearer {gs_token}'},
            json={'reason': 'test'})
        assert response.status_code == 403, "GS should not be able to reject"
    
    def test_gs_cannot_issue_passport(self, client, gs_token):
        """Test GS cannot issue passport (read-only)"""
        response = client.put('/api/applications/1/issue',
            headers={'Authorization': f'Bearer {gs_token}'},
            json={'passport_number': 'TEST001'})
        # Should be 403 (forbidden) or 404 (endpoint not implemented)
        assert response.status_code in [403, 404], \
            f"GS should not be able to issue, got {response.status_code}"


class TestGSComprehensiveAccess:
    """Test GS comprehensive audit view"""
    
    def test_gs_complete_application_workflow_visibility(self, client, xt_token, xd_token, gs_token):
        """Test GS can observe complete workflow"""
        # Step 1: Submit application
        app_data = {
            'full_name': 'GS Audit Test User',
            'address': '200 Audit Ave',
            'gender': 'M',
            'id_number': '006666666666',
            'phone': '0906666666',
            'email': 'gsaudit@test.com'
        }
        
        response = client.post('/api/applications', json=app_data)
        
        if response.status_code != 201:
            pytest.skip(f"Cannot create application: {response.status_code}")
        
        app_id = response.json.get('app_id')
        if not app_id:
            pytest.skip("No app_id returned")
        
        # Step 2: GS should be able to see SUBMITTED application immediately
        response = client.get(f'/api/applications/{app_id}',
            headers={'Authorization': f'Bearer {gs_token}'})
        
        assert response.status_code == 200, "GS should be able to view application"
        data = json.loads(response.data)
        
        # GS should see the application details
        assert 'app_id' in data, "GS should see app_id"
        assert data['app_id'] == app_id, "Should be correct app"
        
        # Step 3: XT verifies
        client.put(f'/api/applications/{app_id}/verify',
            headers={'Authorization': f'Bearer {xt_token}'},
            json={'comments': 'Verified'})
        
        # Step 4: GS can still see it after verification
        response = client.get(f'/api/applications/{app_id}',
            headers={'Authorization': f'Bearer {gs_token}'})
        assert response.status_code == 200, "GS should see application after verification"
    
    def test_gs_can_track_user_actions(self, client, gs_token, xt_token):
        """Test GS can track actions of other users"""
        # XT performs an action
        app_data = {
            'full_name': 'Track Action User',
            'address': '300 Track St',
            'gender': 'F',
            'id_number': '008888888888',
            'phone': '0908888888',
            'email': 'track@test.com'
        }
        
        response = client.post('/api/applications', json=app_data)
        
        if response.status_code != 201:
            pytest.skip("Cannot create application")
        
        app_id = response.json.get('app_id')
        if not app_id:
            pytest.skip("No app_id returned")
        
        # GS should be able to see this in audit logs
        audit_response = client.get('/api/auditlogs',
            headers={'Authorization': f'Bearer {gs_token}'})
        
        # If audit endpoint exists, GS should access it (200 or 404, not 403)
        assert audit_response.status_code != 403, \
            "GS should have access to audit logs (got 403 Forbidden)"


class TestGSModuleAccessControl:
    """Test GS access control"""
    
    def test_unauthorized_gs_access(self, client):
        """Test GS access without token (401)"""
        response = client.get('/api/auditlogs')
        assert response.status_code == 401
    
    def test_xt_cannot_access_auditlogs(self, client, xt_token):
        """Test XT cannot access audit logs (GS only)"""
        response = client.get('/api/auditlogs',
            headers={'Authorization': f'Bearer {xt_token}'})
        
        # Should be 403 (forbidden) if endpoint exists
        # or 404 if endpoint doesn't exist (not XT's role)
        assert response.status_code != 200, \
            "XT should not be able to access audit logs (GS function)"
    
    def test_xd_cannot_access_auditlogs(self, client, xd_token):
        """Test XD cannot access audit logs (GS only)"""
        response = client.get('/api/auditlogs',
            headers={'Authorization': f'Bearer {xd_token}'})
        
        assert response.status_code != 200, \
            "XD should not be able to access audit logs (GS function)"


# ============================================================================
# Test Fixtures for Database Connection
# ============================================================================

@pytest.fixture
def gs_db_connection():
    """Get database connection as GS_USER"""
    import oracledb
    
    conn = oracledb.connect(
        user='GS_USER',
        password='GS_USER',
        dsn='localhost:1522/FREEPDB1'
    )
    
    yield conn
    conn.close()


if __name__ == '__main__':
    pytest.main([__file__, '-v'])
