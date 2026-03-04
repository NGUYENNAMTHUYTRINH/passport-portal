"""
Encryption and decryption utilities using Fernet symmetric encryption.
"""
import os
from cryptography.fernet import Fernet
from dotenv import load_dotenv

# Load environment variables
load_dotenv()

# Get encryption key from environment
ENCRYPT_KEY = os.getenv('DATA_ENCRYPT_KEY')

# Flag to track if encryption is available
ENCRYPTION_ENABLED = False
cipher = None

if ENCRYPT_KEY:
    try:
        cipher = Fernet(ENCRYPT_KEY.encode())
        ENCRYPTION_ENABLED = True
    except Exception as e:
        print(f"Warning: Invalid encryption key: {e}")
else:
    print("Warning: DATA_ENCRYPT_KEY not set. Encryption disabled.")


def encrypt_data(plaintext: str) -> str:
    """
    Encrypt a plaintext string.
    
    Args:
        plaintext: The string to encrypt
        
    Returns:
        Base64-encoded ciphertext string (or plaintext if encryption disabled)
    """
    if not plaintext:
        return plaintext
    
    if not ENCRYPTION_ENABLED or not cipher:
        return plaintext  # Return as-is if encryption not available
    
    encrypted_bytes = cipher.encrypt(plaintext.encode())
    return encrypted_bytes.decode()


def decrypt_data(ciphertext: str) -> str:
    """
    Decrypt a ciphertext string.
    
    Args:
        ciphertext: The Base64-encoded encrypted string
        
    Returns:
        Decrypted plaintext string
    """
    if not ciphertext:
        return ciphertext
    
    if not ENCRYPTION_ENABLED or not cipher:
        return ciphertext  # Return as-is if encryption not available
    
    try:
        decrypted_bytes = cipher.decrypt(ciphertext.encode())
        return decrypted_bytes.decode()
    except Exception as e:
        # If decryption fails, return original (might be plaintext)
        # This handles legacy unencrypted data
        return ciphertext


def encrypt_dict_fields(data: dict, fields: list) -> dict:
    """
    Encrypt specified fields in a dictionary.
    
    Args:
        data: Dictionary containing data
        fields: List of field names to encrypt
        
    Returns:
        Dictionary with encrypted fields
    """
    result = data.copy()
    for field in fields:
        if field in result and result[field]:
            result[field] = encrypt_data(str(result[field]))
    return result


def decrypt_dict_fields(data: dict, fields: list) -> dict:
    """
    Decrypt specified fields in a dictionary.
    
    Args:
        data: Dictionary containing encrypted data
        fields: List of field names to decrypt
        
    Returns:
        Dictionary with decrypted fields
    """
    result = data.copy()
    for field in fields:
        if field in result and result[field]:
            result[field] = decrypt_data(result[field])
    return result
