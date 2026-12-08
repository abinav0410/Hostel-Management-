-- ============================================================================
-- Hostel Management System - Database Schema
-- Focus: Room Allotment & Rental Details
-- Compatible with SQLite 3.31+ (and easily adaptable to PostgreSQL/MySQL)
-- ============================================================================

PRAGMA foreign_keys = ON;

-- Drop views if they exist
DROP VIEW IF EXISTS v_invoice_balances;
DROP VIEW IF EXISTS v_active_allotments;
DROP VIEW IF EXISTS v_room_occupancy;

-- Drop tables in reverse dependency order
DROP TABLE IF EXISTS rent_payments;
DROP TABLE IF EXISTS rent_invoices;
DROP TABLE IF EXISTS room_allotments;
DROP TABLE IF EXISTS residents;
DROP TABLE IF EXISTS rooms;
DROP TABLE IF EXISTS room_types;
DROP TABLE IF EXISTS hostels;

-- ----------------------------------------------------------------------------
-- 1. Hostels (Buildings / Blocks)
-- ----------------------------------------------------------------------------
CREATE TABLE hostels (
    hostel_id     INTEGER PRIMARY KEY AUTOINCREMENT,
    hostel_name   TEXT NOT NULL UNIQUE,
    gender_policy TEXT NOT NULL CHECK (gender_policy IN ('Male', 'Female', 'Co-ed')),
    total_floors  INTEGER NOT NULL CHECK (total_floors > 0),
    warden_name   TEXT NOT NULL,
    warden_phone  TEXT NOT NULL,
    created_at    TEXT NOT NULL DEFAULT (CURRENT_TIMESTAMP)
);

-- ----------------------------------------------------------------------------
-- 2. Room Types (Pricing & Capacity Templates)
-- ----------------------------------------------------------------------------
CREATE TABLE room_types (
    room_type_id     INTEGER PRIMARY KEY AUTOINCREMENT,
    type_name        TEXT NOT NULL UNIQUE,
    capacity         INTEGER NOT NULL CHECK (capacity > 0),
    monthly_rent     NUMERIC(10, 2) NOT NULL CHECK (monthly_rent >= 0),
    security_deposit NUMERIC(10, 2) NOT NULL CHECK (security_deposit >= 0),
    description      TEXT
);

-- ----------------------------------------------------------------------------
-- 3. Rooms
-- ----------------------------------------------------------------------------
CREATE TABLE rooms (
    room_id      INTEGER PRIMARY KEY AUTOINCREMENT,
    hostel_id    INTEGER NOT NULL,
    room_type_id INTEGER NOT NULL,
    room_number  TEXT NOT NULL,
    floor_number INTEGER NOT NULL CHECK (floor_number >= 0),
    status       TEXT NOT NULL DEFAULT 'Available'
                     CHECK (status IN ('Available', 'Full', 'Maintenance')),
    UNIQUE (hostel_id, room_number),
    FOREIGN KEY (hostel_id) REFERENCES hostels (hostel_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    FOREIGN KEY (room_type_id) REFERENCES room_types (room_type_id)
        ON UPDATE CASCADE ON DELETE RESTRICT
);

-- ----------------------------------------------------------------------------
-- 4. Residents (Students / Tenants)
-- ----------------------------------------------------------------------------
CREATE TABLE residents (
    resident_id          INTEGER PRIMARY KEY AUTOINCREMENT,
    full_name            TEXT NOT NULL,
    gender               TEXT NOT NULL CHECK (gender IN ('Male', 'Female', 'Other')),
    email                TEXT NOT NULL UNIQUE,
    phone                TEXT NOT NULL,
    guardian_name        TEXT,
    guardian_phone       TEXT,
    course_or_department TEXT,
    enrollment_number    TEXT UNIQUE,
    status               TEXT NOT NULL DEFAULT 'Active'
                             CHECK (status IN ('Active', 'Checked-Out', 'Suspended')),
    created_at           TEXT NOT NULL DEFAULT (CURRENT_TIMESTAMP)
);

-- ----------------------------------------------------------------------------
-- 5. Room Allotments (Assigns a Resident to a Room & Bed)
-- ----------------------------------------------------------------------------
CREATE TABLE room_allotments (
    allotment_id            INTEGER PRIMARY KEY AUTOINCREMENT,
    resident_id             INTEGER NOT NULL,
    room_id                 INTEGER NOT NULL,
    bed_number              INTEGER NOT NULL CHECK (bed_number > 0),
    check_in_date           DATE NOT NULL,
    expected_check_out_date DATE,
    actual_check_out_date   DATE,
    agreed_monthly_rent     NUMERIC(10, 2) NOT NULL CHECK (agreed_monthly_rent >= 0),
    security_deposit_paid   NUMERIC(10, 2) NOT NULL DEFAULT 0 CHECK (security_deposit_paid >= 0),
    allotment_status        TEXT NOT NULL DEFAULT 'Active'
                                CHECK (allotment_status IN ('Active', 'Vacated', 'Transferred', 'Cancelled')),
    remarks                 TEXT,
    created_at              TEXT NOT NULL DEFAULT (CURRENT_TIMESTAMP),
    CHECK (actual_check_out_date IS NULL OR actual_check_out_date >= check_in_date),
    FOREIGN KEY (resident_id) REFERENCES residents (resident_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    FOREIGN KEY (room_id) REFERENCES rooms (room_id)
        ON UPDATE CASCADE ON DELETE RESTRICT
);

-- Enforce: A resident can have at most ONE active allotment at a time
CREATE UNIQUE INDEX idx_one_active_allotment_per_resident
    ON room_allotments (resident_id)
    WHERE allotment_status = 'Active';

-- Enforce: A specific bed in a room can have at most ONE active occupant
CREATE UNIQUE INDEX idx_one_active_occupant_per_bed
    ON room_allotments (room_id, bed_number)
    WHERE allotment_status = 'Active';

-- ----------------------------------------------------------------------------
-- 6. Rent Invoices (Monthly Rental & Utility Billing)
-- ----------------------------------------------------------------------------
CREATE TABLE rent_invoices (
    invoice_id      INTEGER PRIMARY KEY AUTOINCREMENT,
    allotment_id    INTEGER NOT NULL,
    billing_month   TEXT NOT NULL, -- Format: 'YYYY-MM'
    rent_amount     NUMERIC(10, 2) NOT NULL CHECK (rent_amount >= 0),
    utility_charges NUMERIC(10, 2) NOT NULL DEFAULT 0 CHECK (utility_charges >= 0),
    late_fee        NUMERIC(10, 2) NOT NULL DEFAULT 0 CHECK (late_fee >= 0),
    discount        NUMERIC(10, 2) NOT NULL DEFAULT 0 CHECK (discount >= 0),
    total_amount    NUMERIC(10, 2) GENERATED ALWAYS AS
                        (rent_amount + utility_charges + late_fee - discount) STORED,
    due_date        DATE NOT NULL,
    invoice_status  TEXT NOT NULL DEFAULT 'Pending'
                        CHECK (invoice_status IN ('Pending', 'Partially Paid', 'Paid', 'Overdue', 'Waived')),
    created_at      TEXT NOT NULL DEFAULT (CURRENT_TIMESTAMP),
    UNIQUE (allotment_id, billing_month),
    FOREIGN KEY (allotment_id) REFERENCES room_allotments (allotment_id)
        ON UPDATE CASCADE ON DELETE RESTRICT
);

-- ----------------------------------------------------------------------------
-- 7. Rent Payments (Supports Partial & Full Payments)
-- ----------------------------------------------------------------------------
CREATE TABLE rent_payments (
    payment_id      INTEGER PRIMARY KEY AUTOINCREMENT,
    invoice_id      INTEGER NOT NULL,
    payment_date    DATE NOT NULL,
    amount_paid     NUMERIC(10, 2) NOT NULL CHECK (amount_paid > 0),
    payment_method  TEXT NOT NULL CHECK (payment_method IN ('UPI', 'Bank Transfer', 'Card', 'Cash')),
    transaction_ref TEXT UNIQUE,
    received_by     TEXT,
    notes           TEXT,
    created_at      TEXT NOT NULL DEFAULT (CURRENT_TIMESTAMP),
    FOREIGN KEY (invoice_id) REFERENCES rent_invoices (invoice_id)
        ON UPDATE CASCADE ON DELETE RESTRICT
);

-- Performance indexes for common lookups
CREATE INDEX idx_rooms_hostel ON rooms (hostel_id);
CREATE INDEX idx_allotments_room_status ON room_allotments (room_id, allotment_status);
CREATE INDEX idx_invoices_status_due ON rent_invoices (invoice_status, due_date);
CREATE INDEX idx_payments_invoice ON rent_payments (invoice_id);

-- ============================================================================
-- Operational Views
-- ============================================================================

-- View 1: Real-time room occupancy and available beds
CREATE VIEW v_room_occupancy AS
SELECT
    h.hostel_name,
    h.gender_policy,
    r.room_id,
    r.room_number,
    r.floor_number,
    rt.type_name AS room_type,
    rt.capacity,
    rt.monthly_rent AS standard_monthly_rent,
    COUNT(ra.allotment_id) AS occupied_beds,
    (rt.capacity - COUNT(ra.allotment_id)) AS available_beds,
    CASE
        WHEN r.status = 'Maintenance' THEN 'Maintenance'
        WHEN COUNT(ra.allotment_id) >= rt.capacity THEN 'Full'
        ELSE 'Available'
    END AS effective_status
FROM rooms r
JOIN hostels h ON h.hostel_id = r.hostel_id
JOIN room_types rt ON rt.room_type_id = r.room_type_id
LEFT JOIN room_allotments ra
    ON ra.room_id = r.room_id AND ra.allotment_status = 'Active'
GROUP BY r.room_id;

-- View 2: Currently active room allotments
CREATE VIEW v_active_allotments AS
SELECT
    ra.allotment_id,
    res.resident_id,
    res.full_name,
    res.enrollment_number,
    res.phone,
    h.hostel_name,
    r.room_number,
    rt.type_name AS room_type,
    ra.bed_number,
    ra.check_in_date,
    ra.expected_check_out_date,
    ra.agreed_monthly_rent,
    ra.security_deposit_paid
FROM room_allotments ra
JOIN residents res ON res.resident_id = ra.resident_id
JOIN rooms r ON r.room_id = ra.room_id
JOIN hostels h ON h.hostel_id = r.hostel_id
JOIN room_types rt ON rt.room_type_id = r.room_type_id
WHERE ra.allotment_status = 'Active';

-- View 3: Rent invoice balances (total billed, paid, and remaining due)
CREATE VIEW v_invoice_balances AS
SELECT
    ri.invoice_id,
    ri.billing_month,
    res.resident_id,
    res.full_name,
    h.hostel_name,
    r.room_number,
    ri.total_amount,
    COALESCE(SUM(rp.amount_paid), 0) AS total_paid,
    (ri.total_amount - COALESCE(SUM(rp.amount_paid), 0)) AS balance_due,
    ri.due_date,
    ri.invoice_status
FROM rent_invoices ri
JOIN room_allotments ra ON ra.allotment_id = ri.allotment_id
JOIN residents res ON res.resident_id = ra.resident_id
JOIN rooms r ON r.room_id = ra.room_id
JOIN hostels h ON h.hostel_id = r.hostel_id
LEFT JOIN rent_payments rp ON rp.invoice_id = ri.invoice_id
GROUP BY ri.invoice_id;
