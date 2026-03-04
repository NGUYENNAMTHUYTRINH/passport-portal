"""
User Operations Tests
Tests for user-related database operations
"""

import pytest


@pytest.mark.integration
class TestUserOperations:
    """Test suite for user operations"""
    
    def test_query_user_by_username(self, db_cursor):
        """Test querying user by username"""
        db_cursor.execute("""
            SELECT user_id, username, role_id 
            FROM Users 
            WHERE username = :username
        """, {'username': 'xt_user'})
        
        result = db_cursor.fetchone()
        
        assert result is not None, "User xt_user not found"
        assert result[1] == 'xt_user'
        assert result[2] == 1  # XT role
    
    def test_user_password_hash_format(self, db_cursor):
        """Test user password hashes are in bcrypt format"""
        db_cursor.execute("SELECT username, password_hash FROM Users")
        users = db_cursor.fetchall()
        
        for username, password_hash in users:
            # Bcrypt hashes are 60 characters and start with $2
            assert password_hash.startswith('$2'), \
                f"User {username} password hash is not bcrypt format"
            
            assert len(password_hash) == 60, \
                f"User {username} password hash length is {len(password_hash)}, expected 60"
    
    def test_user_role_assignment(self, db_cursor, expected_users):
        """Test users are assigned to correct roles"""
        for expected_user in expected_users:
            db_cursor.execute("""
                SELECT u.username, u.role_id, r.name
                FROM Users u
                JOIN Roles r ON u.role_id = r.role_id
                WHERE u.username = :username
            """, {'username': expected_user['username']})
            
            result = db_cursor.fetchone()
            
            assert result is not None, f"User {expected_user['username']} not found"
            assert result[1] == expected_user['role_id'], \
                f"User {expected_user['username']} has incorrect role_id"
    
    def test_username_uniqueness(self, db_cursor):
        """Test usernames are unique (no duplicates)"""
        db_cursor.execute("""
            SELECT username, COUNT(*) as count
            FROM Users
            GROUP BY username
            HAVING COUNT(*) > 1
        """)
        
        duplicates = db_cursor.fetchall()
        
        assert len(duplicates) == 0, \
            f"Found duplicate usernames: {[row[0] for row in duplicates]}"
    
    def test_user_created_at_timestamp(self, db_cursor):
        """Test users have creation timestamps"""
        db_cursor.execute("SELECT user_id, username, created_at FROM Users")
        users = db_cursor.fetchall()
        
        for user_id, username, created_at in users:
            assert created_at is not None, \
                f"User {username} missing created_at timestamp"
    
    def test_cannot_create_user_with_invalid_role(self, db_connection):
        """Test user creation fails with invalid role_id"""
        cursor = db_connection.cursor()
        
        try:
            # Try to insert user with non-existent role_id
            cursor.execute("""
                INSERT INTO Users (username, password_hash, role_id)
                VALUES ('test_invalid_role', 'dummy_hash', 9999)
            """)
            
            # Should not reach here - foreign key constraint should fail
            pytest.fail("Should not be able to create user with invalid role_id")
            
        except Exception as e:
            # Expected: foreign key constraint violation
            assert 'integrity constraint' in str(e).lower() or 'foreign key' in str(e).lower()
            
        finally:
            db_connection.rollback()
            cursor.close()
    
    def test_user_can_have_multiple_actions(self, db_cursor):
        """Test users can have multiple audit log entries"""
        db_cursor.execute("""
            SELECT u.username, COUNT(a.log_id) as action_count
            FROM Users u
            LEFT JOIN AuditLog a ON u.user_id = a.user_id
            GROUP BY u.username
            ORDER BY u.username
        """)
        
        user_actions = db_cursor.fetchall()
        
        # At least one user should have audit log entries
        total_actions = sum(row[1] for row in user_actions)
        assert total_actions > 0, "No audit log entries found for any user"
    
    def test_query_users_by_role(self, db_cursor):
        """Test querying users by role"""
        # Get XT role users (role_id = 1)
        db_cursor.execute("""
            SELECT u.username, r.name
            FROM Users u
            JOIN Roles r ON u.role_id = r.role_id
            WHERE r.name = :role_name
        """, {'role_name': 'XT'})
        
        xt_users = db_cursor.fetchall()
        
        assert len(xt_users) > 0, "No users found with XT role"
        assert xt_users[0][0] == 'xt_user'
