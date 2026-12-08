-- ============================================================================
-- Hostel Management System - Sample Seed Data
-- ============================================================================

PRAGMA foreign_keys = ON;

-- 1. Hostels
INSERT INTO hostels (hostel_name, gender_policy, total_floors, warden_name, warden_phone) VALUES
    ('Block A - Boys',  'Male',   3, 'Ramesh Kulkarni', '+91-9810011223'),
    ('Block B - Girls', 'Female', 3, 'Sunita Sharma',   '+91-9810044556');

-- 2. Room Types
INSERT INTO room_types (type_name, capacity, monthly_rent, security_deposit, description) VALUES
    ('Single AC',     1, 12000.00, 15000.00, 'Private single occupancy room with AC and attached bath'),
    ('Double Non-AC', 2,  7500.00, 10000.00, 'Shared 2-bed room with study desks and balcony'),
    ('Triple Non-AC', 3,  5500.00,  8000.00, 'Shared 3-bed economy room');

-- 3. Rooms
INSERT INTO rooms (hostel_id, room_type_id, room_number, floor_number, status) VALUES
    -- Block A - Boys (hostel_id = 1)
    (1, 1, 'A-101', 1, 'Full'),
    (1, 2, 'A-102', 1, 'Available'),
    (1, 2, 'A-201', 2, 'Available'),
    (1, 3, 'A-202', 2, 'Maintenance'),
    -- Block B - Girls (hostel_id = 2)
    (2, 1, 'B-101', 1, 'Full'),
    (2, 2, 'B-102', 1, 'Available'),
    (2, 3, 'B-201', 2, 'Available');

-- 4. Residents
INSERT INTO residents (full_name, gender, email, phone, guardian_name, guardian_phone, course_or_department, enrollment_number, status) VALUES
    ('Aarav Mehta',    'Male',   'aarav.mehta@example.edu',    '+91-9900112201', 'Sanjay Mehta',   '+91-9900112299', 'B.Tech CSE',    'CS2024001', 'Active'),
    ('Vikram Nair',    'Male',   'vikram.nair@example.edu',    '+91-9900112202', 'Rajesh Nair',    '+91-9900112298', 'B.Tech ECE',    'EC2024014', 'Active'),
    ('Rohan Das',      'Male',   'rohan.das@example.edu',      '+91-9900112203', 'Amit Das',       '+91-9900112297', 'M.Tech AI',     'AI2025004', 'Active'),
    ('Ananya Verma',   'Female', 'ananya.verma@example.edu',   '+91-9900112204', 'Deepak Verma',   '+91-9900112296', 'B.Tech CSE',    'CS2024022', 'Active'),
    ('Priya Iyer',     'Female', 'priya.iyer@example.edu',     '+91-9900112205', 'Suresh Iyer',    '+91-9900112295', 'MBA',           'MB2025011', 'Active'),
    ('Sneha Kapoor',   'Female', 'sneha.kapoor@example.edu',   '+91-9900112206', 'Nitin Kapoor',   '+91-9900112294', 'B.Sc Physics',  'PH2023009', 'Checked-Out');

-- 5. Room Allotments
-- Historical / Vacated & Transferred allotments
INSERT INTO room_allotments (resident_id, room_id, bed_number, check_in_date, expected_check_out_date, actual_check_out_date, agreed_monthly_rent, security_deposit_paid, allotment_status, remarks) VALUES
    (6, 5, 1, '2025-07-01', '2026-05-31', '2026-05-30', 12000.00, 15000.00, 'Vacated',     'Graduated and checked out'),
    (2, 3, 1, '2026-01-10', '2026-12-31', '2026-07-31',  7500.00, 10000.00, 'Transferred', 'Moved to A-102 to be closer to lab');

-- Active allotments
INSERT INTO room_allotments (resident_id, room_id, bed_number, check_in_date, expected_check_out_date, actual_check_out_date, agreed_monthly_rent, security_deposit_paid, allotment_status, remarks) VALUES
    (1, 1, 1, '2026-08-01', '2027-05-31', NULL, 12000.00, 15000.00, 'Active', 'Single AC allotment'),
    (2, 2, 1, '2026-08-01', '2027-05-31', NULL,  7500.00, 10000.00, 'Active', 'Transferred from A-201'),
    (3, 2, 2, '2026-08-05', '2027-05-31', NULL,  7500.00, 10000.00, 'Active', 'Shares A-102 with Vikram'),
    (4, 5, 1, '2026-08-01', '2027-05-31', NULL, 12000.00, 15000.00, 'Active', 'Single AC allotment'),
    (5, 6, 1, '2026-08-10', '2027-05-31', NULL,  7500.00, 10000.00, 'Active', 'Bed 2 in B-102 currently vacant');

-- 6. Rent Invoices (for Nov 2026 & Dec 2026)
INSERT INTO rent_invoices (allotment_id, billing_month, rent_amount, utility_charges, late_fee, discount, due_date, invoice_status) VALUES
    -- November 2026 invoices
    (3, '2026-11', 12000.00, 650.00,   0.00,   0.00, '2026-11-05', 'Paid'),
    (4, '2026-11',  7500.00, 300.00,   0.00,   0.00, '2026-11-05', 'Paid'),
    (5, '2026-11',  7500.00, 300.00, 250.00,   0.00, '2026-11-05', 'Overdue'),
    (6, '2026-11', 12000.00, 500.00,   0.00, 500.00, '2026-11-05', 'Paid'),
    (7, '2026-11',  7500.00, 250.00,   0.00,   0.00, '2026-11-05', 'Partially Paid'),

    -- December 2026 invoices
    (3, '2026-12', 12000.00, 600.00,   0.00,   0.00, '2026-12-05', 'Paid'),
    (4, '2026-12',  7500.00, 300.00,   0.00,   0.00, '2026-12-05', 'Pending'),
    (5, '2026-12',  7500.00, 300.00,   0.00,   0.00, '2026-12-05', 'Pending'),
    (6, '2026-12', 12000.00, 550.00,   0.00,   0.00, '2026-12-05', 'Partially Paid'),
    (7, '2026-12',  7500.00, 250.00,   0.00,   0.00, '2026-12-05', 'Pending');

-- 7. Rent Payments
INSERT INTO rent_payments (invoice_id, payment_date, amount_paid, payment_method, transaction_ref, received_by, notes) VALUES
    (1, '2026-11-03', 12650.00, 'UPI',           'UPI-20261103-001', 'Accounts Desk', 'Full payment for Nov 2026'),
    (2, '2026-11-04',  7800.00, 'Bank Transfer', 'NEFT-20261104-12', 'Accounts Desk', 'Full payment for Nov 2026'),
    (4, '2026-11-02', 12000.00, 'Card',          'CARD-20261102-88', 'Accounts Desk', 'Merit scholarship discount applied'),
    (5, '2026-11-05',  5000.00, 'UPI',           'UPI-20261105-041', 'Accounts Desk', 'Partial payment; balance 2750 remaining'),
    (6, '2026-12-04', 12600.00, 'UPI',           'UPI-20261204-019', 'Accounts Desk', 'Full payment for Dec 2026'),
    (9, '2026-12-05',  6000.00, 'Bank Transfer', 'NEFT-20261205-07', 'Accounts Desk', 'First installment for Dec 2026');
