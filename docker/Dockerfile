# ============================================
# Passport Portal - Oracle Database Image
# ============================================
# Base: Oracle Database 23ai Free
# Purpose: Complete database with OLS/VPD security pre-configured
# 
# AUTO-SETUP: Scripts run automatically on first container boot
#   - 8 SQL scripts create users, schema, OLS/VPD policies
#   - Data persists in named volume 'passport_portal_oracle_data'
#   - No manual setup needed - just run 'docker compose up -d'
# ============================================

FROM container-registry.oracle.com/database/free:latest

# Copy setup scripts (auto-run on FIRST boot only by Oracle init mechanism)
# These create: 4 security admins, schema, 4 business users, OLS/VPD policies
COPY oracle-scripts/setup/ /opt/oracle/scripts/setup/

# Copy startup scripts (run on EVERY boot for health checks)
COPY oracle-scripts/startup/ /opt/oracle/scripts/startup/

# Set executable permissions and fix line endings (CRLF -> LF for Windows users)
USER root
RUN apt-get update && apt-get install -y dos2unix 2>/dev/null || true && \
    find /opt/oracle/scripts -type f \( -name "*.sh" -o -name "*.sql" \) -print0 | xargs -0 dos2unix 2>/dev/null || \
    find /opt/oracle/scripts -type f \( -name "*.sh" -o -name "*.sql" \) -exec sed -i 's/\r$//' {} \; && \
    chmod -R +x /opt/oracle/scripts/setup/*.sh 2>/dev/null || true && \
    chmod -R +x /opt/oracle/scripts/startup/*.sh 2>/dev/null || true && \
    mkdir -p /opt/oracle/test/sql
USER oracle

# Create startup entry point that checks for script changes
RUN echo '#!/bin/bash' > /opt/oracle/scripts/startup/00_check_setup.sh && \
    echo '# Check if setup scripts changed, re-run if needed' >> /opt/oracle/scripts/startup/00_check_setup.sh && \
    echo 'if [ -x /opt/oracle/scripts/setup/99_auto_rerun.sh ]; then' >> /opt/oracle/scripts/startup/00_check_setup.sh && \
    echo '    /opt/oracle/scripts/setup/99_auto_rerun.sh' >> /opt/oracle/scripts/startup/00_check_setup.sh && \
    echo 'fi' >> /opt/oracle/scripts/startup/00_check_setup.sh && \
    chmod +x /opt/oracle/scripts/startup/00_check_setup.sh

# Health check
HEALTHCHECK --interval=30s --timeout=10s --retries=10 \
    CMD echo "SELECT 1 FROM DUAL;" | sqlplus -s sys/${ORACLE_PWD}@localhost:1521/FREEPDB1 as sysdba | grep -q "1"
