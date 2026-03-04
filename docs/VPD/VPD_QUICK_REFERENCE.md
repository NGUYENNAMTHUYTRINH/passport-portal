# VPD QUICK REFERENCE - CHẠY THỦ CÔNG

## 🚀 CHẠY VPD SCRIPTS (Bằng tay)

### **Bước 1: Vào container**
```bash
docker exec -it passport_oracle bash
```

### **Bước 2: Chạy Step 10 - VPD for Applications**
```bash
sqlplus PP_VPD_ADMIN/PP_VPD_ADMIN@FREEPDB1 @/opt/oracle/scripts/setup/10_vpd_policies.sql
```

### **Bước 3: Chạy Step 11 - VPD for ResidentData**
```bash
sqlplus PP_VPD_ADMIN/PP_VPD_ADMIN@FREEPDB1 @/opt/oracle/scripts/setup/11_vpd_residentdata.sql
```

### **Bước 4: Verify**
```bash
sqlplus sys/dangkhoa@FREEPDB1 as sysdba << EOF
SELECT object_name, policy_name, enable 
FROM DBA_POLICIES 
WHERE object_owner = 'PASSPORT_APP'
ORDER BY object_name, policy_name;
EXIT;
EOF
```

---

## 📊 7 VPD POLICIES SUMMARY

| Policy | Table | User | Type | Predicate |
|--------|-------|------|------|-----------|
| XT_SELECT_POLICY | Applications | XT | SELECT | `status IN ('SUBMITTED','VERIFIED')` |
| XT_UPDATE_POLICY | Applications | XT | UPDATE | `status = 'SUBMITTED'` |
| XD_SELECT_POLICY | Applications | XD | SELECT | `status IN ('VERIFIED','APPROVED','REJECTED')` |
| XD_UPDATE_POLICY | Applications | XD | UPDATE | `status = 'VERIFIED'` |
| LT_SELECT_POLICY | Applications | LT | SELECT | `status IN ('APPROVED','REJECTED','ARCHIVED')` |
| LT_UPDATE_POLICY | Applications | LT | UPDATE | `status = 'APPROVED'` |
| RESIDENT_ACCESS_POLICY | ResidentData | XD,LT | SELECT | `1=0` (block all) |

---

## ⚡ QUICK COMMANDS

### Verify VPD policies
```sql
docker exec -it passport_oracle sqlplus sys/dangkhoa`@FREEPDB1 as sysdba << EOF
SELECT COUNT(*) as total_policies FROM DBA_POLICIES WHERE object_owner = 'PASSPORT_APP';
EXIT;
EOF
```
**Expected:** 7 policies

### Test XT_USER
```sql
docker exec -it passport_oracle sqlplus XT_USER/XT_USER`@FREEPDB1 << EOF
SELECT status, COUNT(*) FROM Applications GROUP BY status;
EXIT;
EOF
```
**Expected:** SUBMITTED, VERIFIED only

### Test XD_USER ResidentData blocking
```sql
docker exec -it passport_oracle sqlplus XD_USER/XD_USER`@FREEPDB1 << EOF
SELECT COUNT(*) FROM PASSPORT_APP.ResidentData;
EXIT;
EOF
```
**Expected:** 0 rows or ORA-01031

---

## 🔄 RE-RUN VPD (Nếu cần fix)

```bash
docker exec -it passport_oracle bash << 'SCRIPT'
cd /opt/oracle/scripts/setup
sqlplus PP_VPD_ADMIN/PP_VPD_ADMIN@FREEPDB1 @10_vpd_policies.sql
sqlplus PP_VPD_ADMIN/PP_VPD_ADMIN@FREEPDB1 @11_vpd_residentdata.sql
SCRIPT
```

---

## ✅ SUCCESS CRITERIA

- [ ] 7 VPD policies trong `DBA_POLICIES`
- [ ] Tất cả `ENABLE = 'YES'`
- [ ] 7 functions với `STATUS = 'VALID'`
- [ ] XT chỉ thấy SUBMITTED/VERIFIED
- [ ] XD chỉ thấy VERIFIED/APPROVED/REJECTED
- [ ] LT chỉ thấy APPROVED/REJECTED/ARCHIVED (qua view)
- [ ] XD & LT: 0 rows từ ResidentData
