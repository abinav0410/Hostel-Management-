# Hostel Management System (Room Allotment & Rental Details)

A normalized relational database design and SQL implementation for managing hostel buildings, room inventory, bed-level room allotments, monthly rent invoicing, and payment tracking.

## Entity-Relationship Diagram

```mermaid
erDiagram
    HOSTELS ||--o{ ROOMS : contains
    ROOM_TYPES ||--o{ ROOMS : categorizes
    ROOMS ||--o{ ROOM_ALLOTMENTS : "assigned in"
    RESIDENTS ||--o{ ROOM_ALLOTMENTS : holds
    ROOM_ALLOTMENTS ||--o{ RENT_INVOICES : generates
    RENT_INVOICES ||--o{ RENT_PAYMENTS : receives

    HOSTELS {
        int hostel_id PK
        string hostel_name UK
        string gender_policy
        int total_floors
        string warden_name
        string warden_phone
    }

    ROOM_TYPES {
        int room_type_id PK
        string type_name UK
        int capacity
        decimal monthly_rent
        decimal security_deposit
    }

    ROOMS {
        int room_id PK
        int hostel_id FK
        int room_type_id FK
        string room_number
        int floor_number
        string status
    }

    RESIDENTS {
        int resident_id PK
        string full_name
        string gender
        string email UK
        string phone
        string enrollment_number UK
        string status
    }

    ROOM_ALLOTMENTS {
        int allotment_id PK
        int resident_id FK
        int room_id FK
        int bed_number
        date check_in_date
        date expected_check_out_date
        date actual_check_out_date
        decimal agreed_monthly_rent
        decimal security_deposit_paid
        string allotment_status
    }

    RENT_INVOICES {
        int invoice_id PK
        int allotment_id FK
        string billing_month
        decimal rent_amount
        decimal utility_charges
        decimal late_fee
        decimal discount
        decimal total_amount
        date due_date
        string invoice_status
    }

    RENT_PAYMENTS {
        int payment_id PK
        int invoice_id FK
        date payment_date
        decimal amount_paid
        string payment_method
        string transaction_ref UK
    }
```

## Key Design Decisions & Business Rules

1. **Normalized Room Pricing (`room_types` vs `rooms`)**: Standard capacity, monthly rent, and security deposit live in `room_types` so rate updates don't duplicate data across rooms.
2. **Locked-in Allotment Rent (`room_allotments.agreed_monthly_rent`)**: When a resident checks in, their agreed monthly rent is snapshotted on the allotment record so future tariff changes do not retroactively alter existing contracts.
3. **Bed-Level Concurrency & Integrity**:
   - Partial unique index `idx_one_active_allotment_per_resident` ensures a resident can only hold one `'Active'` allotment at a time while preserving full history (`'Vacated'`, `'Transferred'`, `'Cancelled'`).
   - Partial unique index `idx_one_active_occupant_per_bed` prevents double-booking the same `(room_id, bed_number)` simultaneously.
4. **Invoice & Partial Payment Separation (`rent_invoices` + `rent_payments`)**:
   - `total_amount` is a generated column (`rent_amount + utility_charges + late_fee - discount`).
   - Multiple partial payments (e.g., installments via UPI/Card/Bank Transfer) can be recorded against a single invoice, and `v_invoice_balances` computes `total_paid` and `balance_due` in real time.
5. **Operational Views**:
   - `v_room_occupancy`: Real-time occupied vs. available beds per room.
   - `v_active_allotments`: Current resident-to-room/bed mapping.
   - `v_invoice_balances`: Outstanding rent balances per resident and billing month.

## Files

- [schema.sql](file:///d:/OneDrive/Desktop/SQL/schema.sql) — Tables, constraints, partial unique indexes, and operational views.
- [seed.sql](file:///d:/OneDrive/Desktop/SQL/seed.sql) — Sample hostels, room types, rooms, residents, allotments, invoices, and payments.
- [queries.sql](file:///d:/OneDrive/Desktop/SQL/queries.sql) — Reporting queries and transactional workflow templates (allotment, payment, check-out).

## Quick Start (SQLite)

```powershell
python -c "import sqlite3; c = sqlite3.connect('hostel.db'); c.executescript(open('schema.sql').read()); c.executescript(open('seed.sql').read()); print('Database initialized!')"
```
