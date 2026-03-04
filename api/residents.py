"""
Residents API - Manage Resident Database (Oracle version)
"""
from flask import Blueprint, request, jsonify
from database.db import execute_query

residents_bp = Blueprint('residents', __name__, url_prefix='/api/residents')


@residents_bp.route('', methods=['GET'])
def list_residents():
    """List all residents in database"""
    query = "SELECT id_number, full_name, address, gender, birth_date FROM RESIDENTDATA ORDER BY full_name"
    rows = execute_query(query, fetch=True)
    
    residents = []
    for row in rows:
        residents.append({
            'id_number': row['id_number'],
            'full_name': row['full_name'],
            'address': row['address'],
            'gender': row['gender'],
            'birth_date': row['birth_date'].strftime('%Y-%m-%d') if row['birth_date'] else None
        })
    
    return jsonify({'residents': residents}), 200


@residents_bp.route('', methods=['POST'])
def add_resident():
    """Add new resident to database"""
    data = request.get_json()
    
    # Validate required fields
    required_fields = ['id_number', 'full_name', 'address', 'gender', 'birth_date']
    for field in required_fields:
        if not data.get(field):
            return jsonify({'error': f'Missing required field: {field}'}), 400
    
    # Check if ID already exists
    check_query = "SELECT id_number FROM RESIDENTDATA WHERE id_number = ?"
    existing = execute_query(check_query, (data['id_number'],), fetch=True)
    
    if existing:
        return jsonify({'error': 'ID number already exists in database'}), 400
    
    # Insert new resident with OLS label
    query = """
        INSERT INTO RESIDENTDATA (id_number, full_name, address, gender, birth_date, OLS_LABEL)
        VALUES (?, ?, ?, ?, TO_DATE(?, 'YYYY-MM-DD'), CHAR_TO_LABEL('PASSPORT_POLICY', 'C:PI'))
    """
    
    try:
        execute_query(query, (
            data['id_number'],
            data['full_name'],
            data['address'],
            data['gender'],
            data['birth_date']
        ))
        
        return jsonify({
            'message': 'Resident added successfully',
            'id_number': data['id_number']
        }), 201
    except Exception as e:
        return jsonify({'error': str(e)}), 500
