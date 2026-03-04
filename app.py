"""
Passport Application System - Flask Backend
Complete backend with RESTful API and web interface.
"""
import os
import time
from flask import Flask, render_template, request, redirect, url_for, g
from flask_cors import CORS
from flask_compress import Compress
from dotenv import load_dotenv

# Load environment variables
load_dotenv()

# Initialize Flask app
app = Flask(__name__)
app.config['SECRET_KEY'] = os.getenv('JWT_SECRET', 'dev-secret-key')
app.config['SEND_FILE_MAX_AGE_DEFAULT'] = 0  # Disable caching
app.config['TEMPLATES_AUTO_RELOAD'] = True  # Force template reload
app.jinja_env.auto_reload = True
app.config['CACHE_TYPE'] = 'null'  # Disable caching

# Enable CORS for API endpoints
CORS(app, resources={r"/api/*": {"origins": "*"}})

# Enable Gzip compression
Compress(app)

# ============================================================================
# Client IP Tracking Middleware (for ODV IP-based access control)
# ============================================================================

def get_client_ip():
    """
    Extract client IP from request
    Handles proxies (X-Forwarded-For header from ngrok/load balancers)
    Falls back to direct connection IP
    
    Returns:
        Client IP address as string
    """
    # Check X-Forwarded-For header (set by ngrok, load balancers)
    if request.headers.get('X-Forwarded-For'):
        # X-Forwarded-For can contain multiple IPs: client, proxy1, proxy2...
        # The leftmost IP is the original client
        return request.headers.get('X-Forwarded-For').split(',')[0].strip()
    
    # Check X-Real-IP header (alternative proxy header)
    if request.headers.get('X-Real-IP'):
        return request.headers.get('X-Real-IP')
    
    # Fall back to remote address (direct connection)
    return request.remote_addr or '127.0.0.1'

@app.before_request
def track_client_ip():
    """
    Middleware to capture client IP before each request
    Stores in Flask g object and propagates to database context
    
    This allows ODV rules to validate against actual client IP
    instead of database connection IP (127.0.0.1 from Flask container)
    """
    from database.db import set_client_ip
    
    client_ip = get_client_ip()
    g.client_ip = client_ip
    
    # Set client IP in database context for all subsequent queries
    set_client_ip(client_ip)

# Register API blueprints
from api.auth import auth_bp
from api.applications import applications_bp
from api.auditlogs import auditlogs_bp
from api.residents import residents_bp
from api.admin import admin_bp

app.register_blueprint(auth_bp)
app.register_blueprint(applications_bp)
app.register_blueprint(auditlogs_bp)
app.register_blueprint(residents_bp)
app.register_blueprint(admin_bp)


# ============================================================================
# Frontend Routes (Templates)
# ============================================================================

@app.route('/')
def home():
    """Landing page - Home"""
    return render_template('home.html')


@app.route('/admin/residents')
def admin_residents():
    """Admin page to manage resident database"""
    return render_template('admin_residents.html')


@app.route('/admin/panel')
def admin_panel():
    """Hidden admin control panel - manage all resources"""
    return render_template('admin_panel.html', v=int(time.time()))


@app.route('/login')
def login():
    """Login page"""
    return render_template('login.html')


@app.route('/register')
def register_passport():
    """Passport application registration form"""
    return render_template('register_form.html')


@app.route('/status')
def applicant_status():
    """Application status tracking page for applicants (public - no authentication)"""
    from database.db import execute_query
    
    id_number = request.args.get('id_number', '').strip()
    email = request.args.get('email', '').strip()
    
    applications = []
    
    # If search parameters provided, query applications
    if id_number:
        try:
            query = """
                SELECT 
                    app_id as id,
                    id_number,
                    full_name,
                    status,
                    TO_CHAR(submitted_at, 'DD/MM/YYYY HH24:MI') as created_at
                FROM PASSPORT_APP.Applications
                WHERE id_number = :1
                ORDER BY submitted_at DESC
            """
            
            # Query as PASSPORT_APP (has FULL OLS privileges - can see all data)
            rows = execute_query(query, (id_number,), fetch=True)
            
            if rows:
                applications = [
                    {
                        'id': row['id'],
                        'full_name': row['full_name'],
                        'status': row['status'],
                        'created_at': row['created_at']
                    }
                    for row in rows
                ]
        except Exception as e:
            print(f"Error querying applications: {e}")
            applications = []
    
    return render_template('applicant_status.html', applications=applications)


# XT - Verification Officer Routes
@app.route('/xt/dashboard')
def xt_dashboard():
    """Verification Officer dashboard"""
    return render_template('xt_dashboard.html')


@app.route('/xt/application/<int:app_id>')
def xt_detail(app_id):
    """Verification Officer detail view"""
    return render_template('xt_detail.html', app_id=app_id)


# XD - Approval Officer Routes
@app.route('/xd/dashboard')
def xd_dashboard():
    """Approval Officer dashboard"""
    return render_template('xd_dashboard.html')


@app.route('/xd/application/<int:app_id>')
def xd_detail(app_id):
    """Approval Officer detail view"""
    return render_template('xd_detail.html', app_id=app_id)


# LT - Archive Officer Routes
@app.route('/lt/dashboard')
def lt_dashboard():
    """Archive Officer dashboard"""
    return render_template('lt_dashboard.html')


@app.route('/lt/application/<int:app_id>')
def lt_application_detail(app_id):
    """Archive Officer application detail view"""
    return render_template('lt_detail.html')


# GS - Supervisor Routes
@app.route('/gs/dashboard')
def gs_dashboard():
    """Supervisor monitoring dashboard"""
    return render_template('gs_dashboard.html')


# ============================================================================
# Error Handlers
# ============================================================================

@app.errorhandler(404)
def not_found(error):
    """Handle 404 errors"""
    return render_template('home.html'), 404


@app.errorhandler(500)
def internal_error(error):
    """Handle 500 errors"""
    return {"error": "Internal server error"}, 500


# ============================================================================
# Application Entry Point
# ============================================================================

if __name__ == '__main__':
    host = os.getenv('APP_HOST', '127.0.0.1')
    port = int(os.getenv('APP_PORT', 5555))
    debug = os.getenv('FLASK_DEBUG', '1') == '1'
    
    print("=" * 60)
    print("PASSPORT APPLICATION SYSTEM")
    print("=" * 60)
    print(f"Server: http://{host}:{port}")
    print(f"Debug mode: {debug}")
    print("=" * 60)
    
    app.run(debug=debug, host=host, port=port)
