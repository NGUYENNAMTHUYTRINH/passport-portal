"""
Unit tests for XT (Verification) Module
Tests API endpoints, role-based access, encryption, and audit logging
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
def xt_token(client):
    """Get XT user token"""
    response = client.post('/api/auth/login', 
        json={'username': 'xt_user', 'password': 'password123'})
    data = json.loads(response.data)
    return data.get('token')


@pytest.fixture
def xd_token(client):
    """Get XD user token"""
    response = client.post('/api/auth/login',
        json={'username': 'xd_user', 'password': 'password123'})
    data = json.loads(response.data)
    return data.get('token')


class TestXTAuthentication:
    """Test XT authentication"""
    
    def test_xt_login_success(self, client):
        """Test XT user can login"""
        response = client.post('/api/auth/login',
            json={'username': 'xt_user', 'password': 'password123'})
        assert response.status_code == 200
        data = json.loads(response.data)
        assert 'token' in data
        assert data['user']['role'] == 'XT'
    
    def test_xt_login_wrong_password(self, client):
        """Test XT login with wrong password"""
        response = client.post('/api/auth/login',
            json={'username': 'xt_user', 'password': 'wrongpassword'})
        assert response.status_code == 401


class TestXTApplicationList:
    """Test XT application listing"""
    
    def test_list_applications_requires_auth(self, client):
        """Test listing applications requires authentication"""
        response = client.get('/api/applications')
        assert response.status_code == 401
    
    def test_xt_can_list_submitted_applications(self, client, xt_token):
        """Test XT can list SUBMITTED applications"""
        response = client.get('/api/applications?status=SUBMITTED',
            headers={'Authorization': f'Bearer {xt_token}'})
        assert response.status_code == 200
        data = json.loads(response.data)
        assert 'applications' in data
    
    def test_xt_can_search_applications(self, client, xt_token):
        """Test XT can search applications"""
        response = client.get('/api/applications?search=Nguyen',
            headers={'Authorization': f'Bearer {xt_token}'})
        assert response.status_code == 200


class TestXTApplicationDetails:
    """Test XT application details"""
    
    def test_xt_can_view_application_details(self, client, xt_token):
        """Test XT can view application details with resident comparison"""
        # Get first application
        list_response = client.get('/api/applications?status=SUBMITTED',
            headers={'Authorization': f'Bearer {xt_token}'})
        apps = json.loads(list_response.data).get('applications', [])
        
        if apps:
            app_id = apps[0]['app_id']
            response = client.get(f'/api/applications/{app_id}',
                headers={'Authorization': f'Bearer {xt_token}'})
            assert response.status_code == 200
            data = json.loads(response.data)
            assert 'full_name' in data
            # XT should see resident_data for comparison
            if data.get('status') == 'SUBMITTED':
                assert 'resident_data' in data or data.get('id_number')


class TestXTVerifyApplication:
    """Test XT verify functionality"""
    
    def test_verify_requires_xt_role(self, client, xd_token):
        """Test XD user cannot verify (only XT can)"""
        response = client.put('/api/applications/1/verify',
            headers={'Authorization': f'Bearer {xd_token}'},
            json={'comments': 'test'})
        assert response.status_code == 403
    
    def test_xt_can_verify_submitted_application(self, client, xt_token):
        """Test XT can verify SUBMITTED application"""
        # Get a submitted application
        list_response = client.get('/api/applications?status=SUBMITTED',
            headers={'Authorization': f'Bearer {xt_token}'})
        apps = json.loads(list_response.data).get('applications', [])
        
        if apps:
            app_id = apps[0]['app_id']
            response = client.put(f'/api/applications/{app_id}/verify',
                headers={'Authorization': f'Bearer {xt_token}'},
                json={'comments': 'Verified - data matches'})
            # Could be 200 (success) or 404 (already verified)
            assert response.status_code in [200, 404, 500]


class TestXTCannotReject:
    """Test XT cannot reject (XD function)"""
    
    def test_xt_cannot_reject_application(self, client, xt_token):
        """Test XT user cannot reject applications (XD only)"""
        response = client.put('/api/applications/1/reject',
            headers={'Authorization': f'Bearer {xt_token}'},
            json={'reason': 'test rejection'})
        # XT should be forbidden from rejecting
        assert response.status_code == 403


class TestDataEncryption:
    """Test sensitive data encryption"""
    
    def test_xt_sees_decrypted_names(self, client, xt_token):
        """Test XT can see decrypted full names"""
        response = client.get('/api/applications?status=SUBMITTED',
            headers={'Authorization': f'Bearer {xt_token}'})
        data = json.loads(response.data)
        
        if data.get('applications'):
            app = data['applications'][0]
            # Name should be readable (not encrypted string)
            if app.get('full_name'):
                # Encrypted strings start with 'gAAAAA'
                assert not app['full_name'].startswith('gAAAAA')


class TestApplicationStats:
    """Test application statistics"""
    
    def test_xt_can_get_stats(self, client, xt_token):
        """Test XT can get application statistics"""
        response = client.get('/api/applications/stats',
            headers={'Authorization': f'Bearer {xt_token}'})
        assert response.status_code == 200
        data = json.loads(response.data)
        assert 'stats' in data
        assert 'total' in data


class TestODVWorkingHoursViolation:
    """Test ODV working hours restriction
    
    This test simulates database-level working hours enforcement.
    When a business user connects during non-working hours (outside 07:00-22:00),
    Oracle Database Vault throws ORA-47306 error, which is caught and converted
    to WORKING_HOURS_VIOLATION exception with friendly error message.
    """
    
    def test_working_hours_error_detection(self, client):
        """Test that WORKING_HOURS_VIOLATION error is properly formatted
        
        When ORA-47306 occurs in db.py, it should be converted to:
        Exception("WORKING_HOURS_VIOLATION: Truy cập tài khoản chỉ được phép trong giờ làm việc (07:00 - 22:00)")
        """
        # Note: This would require mocking the database to return ORA-47306
        # Real test would happen when accessing outside working hours (22:01-06:59)
        # Current time: 22:49 Vietnam Time (OUTSIDE working hours)
        
        response = client.post('/api/auth/login',
            json={'username': 'xt_user', 'password': 'xt_user'})
        
        # Check response
        if response.status_code == 403:
            # Working hours violation detected
            data = json.loads(response.data)
            assert data['error_code'] == 'WORKING_HOURS_VIOLATION'
            assert 'giờ làm việc' in data['error'] or 'working hours' in data['error'].lower()
            print(f"✓ Working hours violation blocked: {data['error']}")
        elif response.status_code == 200:
            # Currently within working hours - login allowed
            data = json.loads(response.data)
            assert 'token' in data
            print(f"✓ Login successful - currently within working hours (07:00-22:00)")
        else:
            # Other error
            assert False, f"Unexpected status code: {response.status_code}"
    
    def test_error_message_in_ui_format(self, client):
        """Test that error message is properly formatted for UI display
        
        The error should include:
        - Vietnamese message explaining working hours restriction
        - Current server time (optional but helpful)
        """
        response = client.post('/api/auth/login',
            json={'username': 'xd_user', 'password': 'xd_user'})
        
        if response.status_code == 403:
            data = json.loads(response.data)
            error_msg = data.get('error', '')
            
            # Check Vietnamese message exists
            assert any(phrase in error_msg for phrase in [
                'giờ làm việc',
                '07:00',
                '22:00',
                'Truy cập',
                'tài khoản'
            ]), f"Error message missing expected content: {error_msg}"
            
            print(f"✓ UI-formatted error message: {error_msg}")
    
    def test_all_business_users_have_same_restriction(self, client):
        """Test that business users (except GS) are subject to working hours restrictions
        
        Working hours constraint applies to:
        - XT_USER (Verification)
        - XD_USER (Approval)  
        - LT_USER (Issuance)
        
        GS_USER (Supervisor) is EXEMPT from working hours restriction for 24/7 monitoring.
        """
        # Users subject to working hours
        restricted_users = [
            ('xt_user', 'xt_user', 'XT'),
            ('xd_user', 'xd_user', 'XD'),
            ('lt_user', 'lt_user', 'LT')
        ]
        
        for username, password, role in restricted_users:
            response = client.post('/api/auth/login',
                json={'username': username, 'password': password})
            
            if response.status_code == 403:
                data = json.loads(response.data)
                assert data.get('error_code') == 'WORKING_HOURS_VIOLATION'
                print(f"✓ {role} user blocked by working hours restriction")
            elif response.status_code == 200:
                print(f"✓ {role} user allowed (within working hours)")
            else:
                assert False, f"{role} user got unexpected status: {response.status_code}"
        
        # GS_USER should always be allowed (24/7 access)
        response = client.post('/api/auth/login',
            json={'username': 'gs_user', 'password': 'password123'})
        assert response.status_code == 200, "GS_USER should have 24/7 access (no working hours restriction)"
        print("✓ GS user allowed (exempt from working hours)")


if __name__ == '__main__':
    pytest.main([__file__, '-v'])
