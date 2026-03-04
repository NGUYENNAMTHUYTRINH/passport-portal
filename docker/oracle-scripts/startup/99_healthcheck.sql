-- ============================================
-- Startup Health Check Script
-- ============================================
-- Run As: SYS/Any user
-- Purpose: Verify database is ready
-- ============================================

SET SERVEROUTPUT ON;
SET ECHO OFF;
SET FEEDBACK OFF;

SELECT 'Database is ready' as STATUS FROM DUAL WHERE 1=1;

EXIT;
