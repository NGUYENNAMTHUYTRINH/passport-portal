"""
Generate encryption and JWT keys for the application
"""
from cryptography.fernet import Fernet
import secrets

# Generate encryption key
encryption_key = Fernet.generate_key().decode()

# Generate JWT secret
jwt_secret = secrets.token_hex(32)

print("=" * 60)
print("GENERATED KEYS - ADD TO .env FILE")
print("=" * 60)
print(f"\nJWT_SECRET={jwt_secret}")
print(f"DATA_ENCRYPT_KEY={encryption_key}")
print("\n" + "=" * 60)
