/**
 * API Utility Functions
 * Helper functions for making API calls with JWT authentication
 */

const API_BASE = window.location.origin + '/api';

// Session timeout settings (in milliseconds)
const SESSION_TIMEOUT = 15 * 60 * 1000;  // 15 minutes
const WARNING_BEFORE_TIMEOUT = 1 * 60 * 1000;  // Show warning 1 minute before
let sessionTimer = null;
let warningTimer = null;
let lastActivityTime = Date.now();

/**
 * Initialize session timeout tracking
 */
function initSessionTimeout() {
    // Reset timer on user activity
    const activityEvents = ['mousedown', 'mousemove', 'keydown', 'scroll', 'touchstart', 'click'];
    activityEvents.forEach(event => {
        document.addEventListener(event, resetSessionTimer, { passive: true });
    });

    // Start the timer
    resetSessionTimer();
}

/**
 * Reset the session timer on user activity
 */
function resetSessionTimer() {
    lastActivityTime = Date.now();

    // Clear existing timers
    if (sessionTimer) clearTimeout(sessionTimer);
    if (warningTimer) clearTimeout(warningTimer);

    // Only set timers if user is logged in
    if (!getToken()) return;

    // Set warning timer
    warningTimer = setTimeout(() => {
        showSessionWarning();
    }, SESSION_TIMEOUT - WARNING_BEFORE_TIMEOUT);

    // Set logout timer
    sessionTimer = setTimeout(() => {
        sessionExpired();
    }, SESSION_TIMEOUT);
}

/**
 * Show session expiry warning
 */
function showSessionWarning() {
    const warningDiv = document.createElement('div');
    warningDiv.id = 'session-warning';
    warningDiv.className = 'alert alert-warning position-fixed bottom-0 end-0 m-3 shadow';
    warningDiv.style.zIndex = '9999';
    warningDiv.innerHTML = `
        <i class="bi bi-exclamation-triangle me-2"></i>
        <strong>Session Expiring!</strong> Your session will expire in 1 minute due to inactivity.
        <button onclick="this.parentElement.remove(); resetSessionTimer();" class="btn btn-sm btn-warning ms-2">
            Stay Logged In
        </button>
    `;

    // Remove existing warning if any
    const existing = document.getElementById('session-warning');
    if (existing) existing.remove();

    document.body.appendChild(warningDiv);

    // Auto-remove warning after 10 seconds if user interacts
    setTimeout(() => {
        const warning = document.getElementById('session-warning');
        if (warning) warning.remove();
    }, 10000);
}

/**
 * Handle session expiry
 */
function sessionExpired() {
    clearToken();

    // Show expired message
    alert('Your session has expired due to inactivity. Please login again.');

    // Redirect to login
    window.location.href = '/login';
}

// Initialize session timeout when page loads (if logged in)
if (typeof document !== 'undefined') {
    document.addEventListener('DOMContentLoaded', () => {
        if (getToken()) {
            initSessionTimeout();
        }
    });
}

/**
 * Get JWT token from localStorage
 */
function getToken() {
    return localStorage.getItem('jwt_token');
}

/**
 * Set JWT token in localStorage
 */
function setToken(token) {
    localStorage.setItem('jwt_token', token);
}

/**
 * Remove JWT token from localStorage
 */
function clearToken() {
    localStorage.removeItem('jwt_token');
    localStorage.removeItem('user_info');
}

/**
 * Get current user info from localStorage
 */
function getCurrentUser() {
    const userStr = localStorage.getItem('user_info');
    return userStr ? JSON.parse(userStr) : null;
}

/**
 * Set user info in localStorage
 */
function setCurrentUser(user) {
    localStorage.setItem('user_info', JSON.stringify(user));
}

/**
 * Make an authenticated API request
 */
async function apiRequest(endpoint, options = {}) {
    const token = getToken();

    const headers = {
        'Content-Type': 'application/json',
        ...options.headers
    };

    if (token) {
        headers['Authorization'] = `Bearer ${token}`;
    }

    const response = await fetch(API_BASE + endpoint, {
        ...options,
        headers
    });

    if (response.status === 401) {
        // Token expired or invalid
        clearToken();
        window.location.href = '/login';
        throw new Error('Authentication required');
    }
    
    if (response.status === 403) {
        // Forbidden - could be working hours violation
        const contentType = response.headers.get('content-type');
        if (contentType && contentType.includes('application/json')) {
            const errorData = await response.json();
            if (errorData.error_code === 'WORKING_HOURS_VIOLATION') {
                throw new Error(errorData.error || 'Truy cập tài khoản chỉ được phép trong giờ làm việc (07:00 - 22:00)');
            }
        }
    }

    // Check content type to determine how to parse
    const contentType = response.headers.get('content-type');
    let data;
    
    if (contentType && contentType.includes('application/json')) {
        try {
            data = await response.json();
        } catch (e) {
            throw new Error(`Failed to parse JSON response: ${e.message}`);
        }
    } else {
        // Response is not JSON (likely HTML error page)
        const text = await response.text();
        throw new Error(`Server error (${response.status}): ${text.substring(0, 100)}`);
    }

    if (!response.ok) {
        throw new Error(data.error || 'Request failed');
    }

    return data;
}

/**
 * Format error message for display
 * @param {Error} error - Error object
 * @returns {string} Formatted error message
 */
function formatErrorMessage(error) {
    const errorMsg = error.message || 'An error occurred';
    
    // Check if it's working hours violation
    if (errorMsg.includes('giờ làm việc') || errorMsg.includes('WORKING_HOURS')) {
        return `<strong><i class="bi bi-clock-fill me-2"></i>Truy cập bị từ chối!</strong><br>` +
               `Tài khoản business chỉ được phép truy cập trong giờ làm việc (07:00 - 22:00).<br>` +
               `<small class="text-muted">Hiện tại: ${new Date().toLocaleTimeString('vi-VN', { hour: '2-digit', minute: '2-digit' })}</small>`;
    }
    
    return errorMsg;
}

/**
 * Login user
 */
async function login(username, password) {
    const data = await apiRequest('/auth/login', {
        method: 'POST',
        body: JSON.stringify({ username, password })
    });

    setToken(data.token);
    setCurrentUser(data.user);

    return data.user;
}

/**
 * Logout user
 */
function logout() {
    clearToken();
    window.location.href = '/login';
}

/**
 * Submit passport application
 */
async function submitApplication(formData) {
    return await apiRequest('/applications', {
        method: 'POST',
        body: JSON.stringify(formData)
    });
}

/**
 * Check application status
 */
async function checkApplicationStatus(appId) {
    return await apiRequest(`/applications/status?id=${appId}`);
}

/**
 * Get applications list with optional filters
 * @param {Object} filters - Filter options
 * @param {string} filters.status - Filter by status
 * @param {string} filters.search - Search by name or ID
 * @param {string} filters.date_from - Filter from date (YYYY-MM-DD)
 * @param {string} filters.date_to - Filter to date (YYYY-MM-DD)
 */
async function getApplications(statusOrFilters) {
    let query = '';

    if (typeof statusOrFilters === 'string') {
        // Legacy support: just status
        query = statusOrFilters ? `?status=${statusOrFilters}` : '';
    } else if (typeof statusOrFilters === 'object' && statusOrFilters !== null) {
        // New: filters object
        const params = new URLSearchParams();
        if (statusOrFilters.status) params.append('status', statusOrFilters.status);
        if (statusOrFilters.search) params.append('search', statusOrFilters.search);
        if (statusOrFilters.date_from) params.append('date_from', statusOrFilters.date_from);
        if (statusOrFilters.date_to) params.append('date_to', statusOrFilters.date_to);
        query = params.toString() ? `?${params.toString()}` : '';
    }

    return await apiRequest(`/applications${query}`);
}

/**
 * Get application statistics
 */
async function getApplicationStats() {
    return await apiRequest('/applications/stats');
}

/**
 * Get application details
 */
async function getApplication(appId) {
    return await apiRequest(`/applications/${appId}`);
}

/**
 * Verify application (XT)
 */
async function verifyApplication(appId, comments) {
    return await apiRequest(`/applications/${appId}/verify`, {
        method: 'PUT',
        body: JSON.stringify({ verified: true, comments })
    });
}

/**
 * Approve application (XD)
 */
async function approveApplication(appId) {
    return await apiRequest(`/applications/${appId}/approve`, {
        method: 'PUT'
    });
}

/**
 * Reject application (XD)
 */
async function rejectApplication(appId, reason) {
    return await apiRequest(`/applications/${appId}/reject`, {
        method: 'PUT',
        body: JSON.stringify({ reason })
    });
}

/**
 * Archive application (LT)
 */
async function archiveApplication(appId) {
    return await apiRequest(`/applications/${appId}/archive`, {
        method: 'PUT'
    });
}

/**
 * Get audit logs (GS)
 */
async function getAuditLogs(filters = {}) {
    const params = new URLSearchParams(filters).toString();
    const query = params ? `?${params}` : '';
    return await apiRequest(`/auditlogs${query}`);
}

/**
 * Display error message
 */
function showError(message) {
    alert('Error: ' + message);
}

/**
 * Display success message
 */
function showSuccess(message) {
    alert('Success: ' + message);
}

/**
 * Format date for display
 */
function formatDate(dateString) {
    if (!dateString) return 'N/A';
    const date = new Date(dateString);
    return date.toLocaleDateString() + ' ' + date.toLocaleTimeString();
}
