-- ============================================================================
-- Hostel Management System - Operational & Analytical Queries
-- ============================================================================

-- 1. Check all rooms with available beds (excluding rooms under maintenance)
SELECT
    hostel_name,
    room_number,
    floor_number,
    room_type,
    capacity,
    occupied_beds,
    available_beds,
    standard_monthly_rent
FROM v_room_occupancy
WHERE effective_status = 'Available'
ORDER BY hostel_name, room_number;

-- 2. Hostel-level occupancy & capacity summary
SELECT
    hostel_name,
    COUNT(*) AS total_rooms,
    SUM(capacity) AS total_beds,
    SUM(occupied_beds) AS occupied_beds,
    SUM(available_beds) AS available_beds,
    ROUND(100.0 * SUM(occupied_beds) / SUM(capacity), 1) AS occupancy_pct
FROM v_room_occupancy
WHERE effective_status != 'Maintenance'
GROUP BY hostel_name;

-- 3. List all active residents and their current room/bed allotment
SELECT
    full_name,
    enrollment_number,
    hostel_name,
    room_number,
    bed_number,
    room_type,
    check_in_date,
    agreed_monthly_rent
FROM v_active_allotments
ORDER BY hostel_name, room_number, bed_number;

-- 4. Find all unpaid, partially paid, or overdue rent invoices
SELECT
    invoice_id,
    billing_month,
    full_name,
    hostel_name,
    room_number,
    total_amount,
    total_paid,
    balance_due,
    due_date,
    invoice_status
FROM v_invoice_balances
WHERE balance_due > 0
ORDER BY due_date ASC, hostel_name, room_number;

-- 5. Monthly revenue & collection report by hostel and billing month
SELECT
    h.hostel_name,
    ri.billing_month,
    COUNT(ri.invoice_id) AS total_invoices,
    SUM(ri.total_amount) AS total_billed,
    COALESCE(SUM(p.paid_sum), 0) AS total_collected,
    SUM(ri.total_amount) - COALESCE(SUM(p.paid_sum), 0) AS total_outstanding
FROM rent_invoices ri
JOIN room_allotments ra ON ra.allotment_id = ri.allotment_id
JOIN rooms r ON r.room_id = ra.room_id
JOIN hostels h ON h.hostel_id = r.hostel_id
LEFT JOIN (
    SELECT invoice_id, SUM(amount_paid) AS paid_sum
    FROM rent_payments
    GROUP BY invoice_id
) p ON p.invoice_id = ri.invoice_id
GROUP BY h.hostel_name, ri.billing_month
ORDER BY ri.billing_month DESC, h.hostel_name;

-- 6. Resident payment history & allotment timeline (e.g., for Vikram Nair)
SELECT
    res.full_name,
    r.room_number,
    ra.bed_number,
    ra.check_in_date,
    ra.actual_check_out_date,
    ra.allotment_status,
    ri.billing_month,
    ri.total_amount,
    rp.payment_date,
    rp.amount_paid,
    rp.payment_method,
    rp.transaction_ref
FROM residents res
JOIN room_allotments ra ON ra.resident_id = res.resident_id
JOIN rooms r ON r.room_id = ra.room_id
LEFT JOIN rent_invoices ri ON ri.allotment_id = ra.allotment_id
LEFT JOIN rent_payments rp ON rp.invoice_id = ri.invoice_id
WHERE res.enrollment_number = 'EC2024014'
ORDER BY ra.check_in_date DESC, ri.billing_month DESC;

-- ============================================================================
-- Example Transactional Workflows (Reference Templates)
-- ============================================================================

-- A. Allot a room to a new resident (run inside a transaction)
-- BEGIN TRANSACTION;
-- INSERT INTO room_allotments (
--     resident_id, room_id, bed_number, check_in_date,
--     agreed_monthly_rent, security_deposit_paid, allotment_status
-- )
-- SELECT
--     :resident_id, r.room_id, :bed_number, DATE('now'),
--     rt.monthly_rent, rt.security_deposit, 'Active'
-- FROM rooms r
-- JOIN room_types rt ON rt.room_type_id = r.room_type_id
-- WHERE r.room_id = :room_id;
-- COMMIT;

-- B. Record a rent payment and update invoice status
-- BEGIN TRANSACTION;
-- INSERT INTO rent_payments (invoice_id, payment_date, amount_paid, payment_method, transaction_ref, received_by)
-- VALUES (:invoice_id, DATE('now'), :amount_paid, :payment_method, :transaction_ref, :staff_name);
--
-- UPDATE rent_invoices
-- SET invoice_status = CASE
--     WHEN (SELECT COALESCE(SUM(amount_paid), 0) FROM rent_payments WHERE invoice_id = :invoice_id) >= total_amount THEN 'Paid'
--     ELSE 'Partially Paid'
-- END
-- WHERE invoice_id = :invoice_id;
-- COMMIT;

-- C. Vacate / Check-out a resident
-- BEGIN TRANSACTION;
-- UPDATE room_allotments
-- SET allotment_status = 'Vacated',
--     actual_check_out_date = DATE('now')
-- WHERE allotment_id = :allotment_id AND allotment_status = 'Active';
--
-- UPDATE residents
-- SET status = 'Checked-Out'
-- WHERE resident_id = :resident_id;
-- COMMIT;
