# Use Case Diagram

## Overview

This diagram shows all actors and their interactions with the Passport Portal System under Mandatory Access Control (MAC).

---

## Actors

| Actor | Code | Clearance | Description |
|-------|------|-----------|-------------|
| Citizen | - | None | Submits passport applications |
| Verification Dept | XT | CONFIDENTIAL | Verifies citizen information |
| Approval Dept | XD | SECRET | Makes approval decisions |
| Storage Dept | LT | UNCLASSIFIED | Issues passports |
| Supervision Dept | GS | TOP_SECRET | Monitors all activities |

---

## Use Case Diagram

```mermaid
flowchart TB
    subgraph Actors
        Citizen((Citizen))
        XT((XT))
        XD((XD))
        LT((LT))
        GS((GS))
    end

    subgraph System["Passport Portal System"]
        subgraph Public["Public Access"]
            UC1[Submit Application]
            UC2[Check Status]
        end
        
        subgraph Confidential["CONFIDENTIAL Level"]
            UC3[View Resident Database]
            UC4[Verify Personal Info]
        end
        
        subgraph Secret["SECRET Level"]
            UC5[View Applications]
            UC6[Update Verification Status]
            UC7[View Verified Applications]
            UC8[Approve Application]
            UC9[Reject Application]
        end
        
        subgraph Unclassified["UNCLASSIFIED Level"]
            UC10[View Approval Results]
            UC11[Update Issuance Status]
            UC12[Notify Citizen]
        end
        
        subgraph TopSecret["TOP_SECRET Level"]
            UC13[View Audit Logs]
            UC14[Monitor All Activities]
            UC15[Write Supervision Notes]
        end
    end

    Citizen --> UC1
    Citizen --> UC2

    XT --> UC3
    XT --> UC4
    XT --> UC5
    XT --> UC6

    XD --> UC5
    XD --> UC7
    XD --> UC8
    XD --> UC9
    XD -.->|DENIED| UC3

    LT --> UC10
    LT --> UC11
    LT --> UC12
    LT -.->|DENIED| UC5

    GS --> UC13
    GS --> UC14
    GS --> UC15
```

---

## Use Cases by Department

### Citizen (No Authentication)

| Use Case | Description | MAC Level |
|----------|-------------|-----------|
| Submit Application | Submit passport application form | Public |
| Check Status | View application status | Public |

### XT (Verification Department)

| Use Case | Description | MAC Level | Allowed |
|----------|-------------|-----------|---------|
| View Resident Database | Access citizen records for verification | CONFIDENTIAL | Yes |
| Verify Personal Info | Compare application with resident data | CONFIDENTIAL | Yes |
| View Applications | See submitted applications | SECRET | Yes |
| Update Verification Status | Mark application as verified | SECRET | Yes |
| View Approval Results | See what XD decided | SECRET | No |
| View Audit Logs | See system logs | TOP_SECRET | No |

### XD (Approval Department)

| Use Case | Description | MAC Level | Allowed |
|----------|-------------|-----------|---------|
| View Applications | See application forms | SECRET | Yes (no personal info) |
| View Verified Applications | Filter by status=VERIFIED | SECRET | Yes |
| Approve Application | Grant approval | SECRET | Yes |
| Reject Application | Deny application | SECRET | Yes |
| View Resident Database | See citizen records | CONFIDENTIAL | No |
| Know Who Verified | See XT user who verified | SECRET | No |
| View Audit Logs | See system logs | TOP_SECRET | No |

### LT (Storage Department)

| Use Case | Description | MAC Level | Allowed |
|----------|-------------|-----------|---------|
| View Approval Results | See approved/rejected status | UNCLASSIFIED | Yes (limited) |
| Update Archive Status | Mark passport as archived | UNCLASSIFIED | Yes |
| Notify Citizen | Send notification | UNCLASSIFIED | Yes |
| View Personal Info | Access names, addresses | CONFIDENTIAL | No |
| View Decision Reason | See why approved/rejected | TOP_SECRET | No |
| View Applications | Full application data | SECRET | No |

### GS (Supervision Department)

| Use Case | Description | MAC Level | Allowed |
|----------|-------------|-----------|---------|
| View Audit Logs | Full audit trail access | TOP_SECRET | Yes |
| Monitor All Activities | Track all operations | TOP_SECRET | Yes |
| Write Supervision Notes | Add audit comments | TOP_SECRET | Yes |
| Modify Application Data | Change operational data | - | No (read-only) |

---

## Workflow Diagram

```mermaid
stateDiagram-v2
    [*] --> SUBMITTED : Citizen submits

    SUBMITTED --> VERIFIED : XT verifies
    note right of SUBMITTED : XT reads RESIDENT_DATA
    
    VERIFIED --> APPROVED : XD approves
    VERIFIED --> REJECTED : XD rejects
    note right of VERIFIED : XD cannot see personal info
    
    APPROVED --> ARCHIVED : LT archives
    note right of APPROVED : LT sees decision only
    
    ARCHIVED --> [*] : Passport delivered
    REJECTED --> [*] : Application closed

    note left of SUBMITTED : GS monitors all steps
```

---

## MAC Access Summary

| Use Case | XT | XD | LT | GS |
|----------|----|----|----|----|
| View Resident Data | Yes | No | No | Yes |
| View Personal Info | Yes | No | No | Yes |
| View Application Forms | Yes | Limited | No | Yes |
| Update Verification | Yes | No | No | No |
| Make Approval Decision | No | Yes | No | No |
| View Approval Result | No | Yes | Limited | Yes |
| Issue Passport | No | No | Yes | No |
| View Audit Logs | No | No | No | Yes |
