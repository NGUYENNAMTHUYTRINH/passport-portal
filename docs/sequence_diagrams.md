# Sequence Diagrams

## Overview

These sequence diagrams show the workflow processes with MAC (Mandatory Access Control) enforcement at each step.

---

## 1. Citizen Submits Application

```mermaid
sequenceDiagram
    autonumber
    participant C as Citizen
    participant API as Flask API
    participant MAC as MAC Engine
    participant DB as Oracle DB

    C->>API: POST /api/applications
    Note right of C: Form data: name, ID, address, phone, email
    
    API->>API: Validate input fields
    API->>API: Encrypt sensitive data (Fernet: id_number, name, address, phone, email)
    
    API->>MAC: Set row label = S (SECRET)
    MAC-->>API: Label assigned
    
    API->>DB: INSERT INTO PASSPORT_APPLICATIONS
    Note right of DB: Personal info columns labeled C:PI
    Note right of DB: Status columns labeled S
    DB-->>API: app_id = 1
    
    API->>DB: INSERT INTO AUDIT_LOGS
    Note right of DB: Audit entry labeled TS:AU
    
    API-->>C: Success: Application ID returned
```

---

## 2. XT Verification Workflow

```mermaid
sequenceDiagram
    autonumber
    participant XT as XT User
    participant API as Flask API
    participant MAC as MAC Engine
    participant DB as Oracle DB

    XT->>API: POST /api/auth/login
    API->>DB: Verify credentials
    DB-->>API: User authenticated (role=XT)
    
    rect rgb(240, 240, 240)
        Note over MAC: MAC Session Setup
        API->>MAC: Set clearance = CONFIDENTIAL + PI compartment
        MAC-->>API: Session configured
    end
    
    API-->>XT: JWT token returned

    XT->>API: GET /api/applications?status=SUBMITTED
    
    rect rgb(240, 240, 240)
        Note over MAC: MAC Read Check
        API->>MAC: Check CONFIDENTIAL >= SECRET?
        Note right of MAC: CONFIDENTIAL < SECRET, but XT has PI compartment
        MAC->>DB: SELECT with MAC filtering
        DB-->>API: Applications (full data for XT)
    end
    
    API->>API: Decrypt sensitive data (Fernet)
    API-->>XT: List of submitted applications

    XT->>API: GET /api/residents/{id_number}
    
    rect rgb(240, 240, 240)
        Note over MAC: MAC Check for RESIDENT_DATA
        API->>MAC: Check CONFIDENTIAL + PI?
        MAC-->>API: ALLOWED (XT has PI compartment)
        MAC->>DB: SELECT FROM RESIDENT_DATA
        DB-->>API: Resident record
    end
    
    API-->>XT: Resident data for comparison

    XT->>API: PUT /api/applications/{id}/verify
    API->>DB: UPDATE status = VERIFIED, verified_by = XT
    API->>DB: INSERT INTO AUDIT_LOGS (action=VERIFY)
    API-->>XT: Verification complete
```

---

## 3. XD Approval Workflow

```mermaid
sequenceDiagram
    autonumber
    participant XD as XD User
    participant API as Flask API
    participant MAC as MAC Engine
    participant DB as Oracle DB

    XD->>API: POST /api/auth/login
    API->>DB: Verify credentials
    DB-->>API: User authenticated (role=XD)
    
    rect rgb(240, 240, 240)
        Note over MAC: MAC Session Setup
        API->>MAC: Set clearance = SECRET + AD compartment
        Note right of MAC: XD has SECRET but NO PI compartment
        MAC-->>API: Session configured
    end
    
    API-->>XD: JWT token returned

    XD->>API: GET /api/applications?status=VERIFIED
    
    rect rgb(240, 240, 240)
        Note over MAC: MAC Read Check (Applications)
        API->>MAC: Check SECRET >= SECRET?
        MAC-->>API: ALLOWED for status columns
        MAC->>DB: SELECT (personal info columns filtered)
        DB-->>API: Applications without personal info
    end
    
    API-->>XD: List shows app_id, status, dates (no names, addresses)

    XD->>API: GET /api/residents/{id_number}
    
    rect rgb(255, 220, 220)
        Note over MAC: MAC Check for RESIDENT_DATA
        API->>MAC: Check SECRET for CONFIDENTIAL:PI data?
        MAC-->>API: DENIED (XD lacks PI compartment)
    end
    
    API-->>XD: 403 Forbidden - Access Denied

    XD->>API: PUT /api/applications/{id}/approve
    API->>DB: INSERT INTO APPROVAL_RESULTS (decision=APPROVED)
    API->>DB: UPDATE PASSPORT_APPLICATIONS status = APPROVED
    API->>DB: INSERT INTO AUDIT_LOGS (action=APPROVE)
    API-->>XD: Approval recorded
```

---

## 4. LT Issuance Workflow

```mermaid
sequenceDiagram
    autonumber
    participant LT as LT User
    participant API as Flask API
    participant MAC as MAC Engine
    participant DB as Oracle DB

    Note over LT: LT has lowest clearance (UNCLASSIFIED)

    LT->>API: POST /api/auth/login
    API->>DB: Verify credentials
    DB-->>API: User authenticated (role=LT)
    
    rect rgb(240, 240, 240)
        Note over MAC: MAC Session Setup
        API->>MAC: Set clearance = UNCLASSIFIED (no compartments)
        MAC-->>API: Session configured
    end
    
    API-->>LT: JWT token returned

    LT->>API: GET /api/approvals?status=APPROVED
    
    rect rgb(240, 240, 240)
        Note over MAC: MAC Read Check
        API->>MAC: Check UNCLASSIFIED for S:AD data?
        Note right of MAC: LT can see decision, not decision_reason
        MAC->>DB: SELECT with column filtering
        DB-->>API: Approval results (limited columns)
    end
    
    API-->>LT: List shows app_id, decision, approved_at only

    LT->>API: GET /api/applications/{id}
    
    rect rgb(255, 220, 220)
        Note over MAC: MAC Check for Application Details
        API->>MAC: Check UNCLASSIFIED >= SECRET?
        MAC-->>API: DENIED (UNCLASSIFIED < SECRET)
    end
    
    API-->>LT: 403 Forbidden - Cannot view personal info

    LT->>API: PUT /api/applications/{id}/issue
    
    rect rgb(240, 240, 240)
        Note over MAC: MAC Write Check
        Note right of MAC: LT can write to UNCLASSIFIED level
    end
    
    API->>DB: UPDATE PASSPORT_APPLICATIONS status = ARCHIVED
    API->>DB: INSERT INTO AUDIT_LOGS (action=ISSUE)
    API-->>LT: Passport issuance recorded
```

---

## 5. GS Supervision Workflow

```mermaid
sequenceDiagram
    autonumber
    participant GS as GS User
    participant API as Flask API
    participant MAC as MAC Engine
    participant DB as Oracle DB

    Note over GS: GS has highest clearance (TOP_SECRET)

    GS->>API: POST /api/auth/login
    API->>DB: Verify credentials
    DB-->>API: User authenticated (role=GS)
    
    rect rgb(240, 240, 240)
        Note over MAC: MAC Session Setup
        API->>MAC: Set clearance = TOP_SECRET + ALL compartments
        MAC-->>API: Session configured
    end
    
    API-->>GS: JWT token returned

    GS->>API: GET /api/auditlogs
    
    rect rgb(240, 240, 240)
        Note over MAC: MAC Read Check for AUDIT_LOGS
        API->>MAC: Check TOP_SECRET + AU >= TS:AU?
        MAC-->>API: ALLOWED (full access)
        MAC->>DB: SELECT * FROM AUDIT_LOGS
        DB-->>API: Complete audit trail
    end
    
    API-->>GS: All audit records returned

    GS->>API: GET /api/applications (all statuses)
    
    rect rgb(240, 240, 240)
        Note over MAC: MAC Check for Applications
        API->>MAC: TOP_SECRET >= all levels
        MAC->>DB: SELECT * (no filtering)
        DB-->>API: All applications, all columns
    end
    
    API-->>GS: Complete application data

    GS->>API: PUT /api/applications/{id}/verify
    
    rect rgb(255, 220, 220)
        Note over API: Role Check (RBAC)
        API-->>GS: 403 Forbidden - Role must be XT
    end
    
    Note over GS: GS can read everything but cannot modify operational data
```

---

## MAC Access Summary

| Step | User | Data | Classification | Result |
|------|------|------|----------------|--------|
| View applications | XT | Full data | SECRET + CONFIDENTIAL:PI | ALLOWED |
| View resident data | XT | Resident records | CONFIDENTIAL:PI | ALLOWED |
| View applications | XD | Status only | SECRET | ALLOWED (no PI) |
| View resident data | XD | Resident records | CONFIDENTIAL:PI | DENIED |
| View applications | LT | None | SECRET | DENIED |
| View approval results | LT | Decision only | UNCLASSIFIED | ALLOWED (limited) |
| View audit logs | LT | Audit records | TOP_SECRET | DENIED |
| View all data | GS | Everything | TOP_SECRET | ALLOWED |
| Modify data | GS | Applications | - | DENIED (read-only) |

---

## Data Flow Summary

```mermaid
flowchart LR
    subgraph Citizen
        C[Submit Form]
    end
    
    subgraph XT["XT (CONFIDENTIAL)"]
        V1[Read Application]
        V2[Read Resident Data]
        V3[Verify]
    end
    
    subgraph XD["XD (SECRET, no PI)"]
        A1[Read Status Only]
        A2[Approve/Reject]
    end
    
    subgraph LT["LT (UNCLASSIFIED)"]
        I1[Read Decision]
        I2[Issue Passport]
    end
    
    subgraph GS["GS (TOP_SECRET)"]
        G1[Read All]
        G2[Monitor]
    end
    
    C --> V1
    V2 --> V3
    V3 --> A1
    A1 -.->|No personal info| A2
    A2 --> I1
    I1 -.->|No details| I2
    
    G1 -.->|Read only| V1 & A1 & I1
```
