"""Lightweight HTTP server for the Hostel Management System UI backed by hostel.db."""

from contextlib import contextmanager
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import os
import sqlite3
from urllib.parse import urlparse

DB_PATH = os.path.join(os.path.dirname(os.path.abspath(__file__)), "hostel.db")
HTML_PATH = os.path.join(os.path.dirname(os.path.abspath(__file__)), "index.html")
BASE_DIR = os.path.dirname(os.path.abspath(__file__))


@contextmanager
def get_conn():
    conn = sqlite3.connect(DB_PATH)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA foreign_keys = ON")
    try:
        yield conn
        conn.commit()
    except Exception:
        conn.rollback()
        raise
    finally:
        conn.close()


def init_db_if_needed():
    with get_conn() as conn:
        exists = conn.execute(
            "SELECT 1 FROM sqlite_master WHERE type='table' AND name='hostels'"
        ).fetchone()
        if not exists:
            with open(os.path.join(BASE_DIR, "schema.sql"), "r", encoding="utf-8") as f:
                conn.executescript(f.read())
            with open(os.path.join(BASE_DIR, "seed.sql"), "r", encoding="utf-8") as f:
                conn.executescript(f.read())


def rows_to_dicts(rows):
    return [dict(r) for r in rows]


class HostelHandler(BaseHTTPRequestHandler):
    def _send_json(self, status, payload):
        body = json.dumps(payload).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def _read_json(self):
        length = int(self.headers.get("Content-Length", 0))
        if length == 0:
            return {}
        return json.loads(self.rfile.read(length).decode("utf-8"))

    def do_GET(self):
        parsed = urlparse(self.path)
        if parsed.path == "/" or parsed.path == "/index.html":
            with open(HTML_PATH, "rb") as f:
                content = f.read()
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Length", str(len(content)))
            self.end_headers()
            self.wfile.write(content)
            return

        if parsed.path == "/api/overview":
            with get_conn() as conn:
                hostel_summary = rows_to_dicts(conn.execute("""
                    SELECT hostel_name, COUNT(*) AS total_rooms,
                           SUM(capacity) AS total_beds,
                           SUM(occupied_beds) AS occupied_beds,
                           SUM(available_beds) AS available_beds,
                           ROUND(100.0 * SUM(occupied_beds) / SUM(capacity), 1) AS occupancy_pct
                    FROM v_room_occupancy
                    WHERE effective_status != 'Maintenance'
                    GROUP BY hostel_name
                """).fetchall())

                rooms = rows_to_dicts(conn.execute("""
                    SELECT v.*,
                           COALESCE(
                               (SELECT GROUP_CONCAT(ra.bed_number)
                                FROM room_allotments ra
                                WHERE ra.room_id = v.room_id AND ra.allotment_status = 'Active'),
                               ''
                           ) AS occupied_bed_numbers
                    FROM v_room_occupancy v
                    ORDER BY v.hostel_name, v.room_number
                """).fetchall())
                for r in rooms:
                    raw = r.get("occupied_bed_numbers") or ""
                    r["occupied_bed_numbers"] = [int(x) for x in raw.split(",") if x]

                allotments = rows_to_dicts(conn.execute("""
                    SELECT * FROM v_active_allotments
                    ORDER BY hostel_name, room_number, bed_number
                """).fetchall())

                invoices = rows_to_dicts(conn.execute("""
                    SELECT * FROM v_invoice_balances
                    ORDER BY billing_month DESC, due_date ASC, hostel_name, room_number
                """).fetchall())

                unassigned_residents = rows_to_dicts(conn.execute("""
                    SELECT resident_id, full_name, gender, enrollment_number
                    FROM residents
                    WHERE resident_id NOT IN (
                        SELECT resident_id FROM room_allotments WHERE allotment_status = 'Active'
                    )
                    ORDER BY full_name
                """).fetchall())

                revenue_summary = rows_to_dicts(conn.execute("""
                    SELECT h.hostel_name, ri.billing_month,
                           SUM(ri.total_amount) AS total_billed,
                           COALESCE(SUM(p.paid_sum), 0) AS total_collected,
                           SUM(ri.total_amount) - COALESCE(SUM(p.paid_sum), 0) AS total_outstanding
                    FROM rent_invoices ri
                    JOIN room_allotments ra ON ra.allotment_id = ri.allotment_id
                    JOIN rooms r ON r.room_id = ra.room_id
                    JOIN hostels h ON h.hostel_id = r.hostel_id
                    LEFT JOIN (
                        SELECT invoice_id, SUM(amount_paid) AS paid_sum
                        FROM rent_payments GROUP BY invoice_id
                    ) p ON p.invoice_id = ri.invoice_id
                    GROUP BY h.hostel_name, ri.billing_month
                    ORDER BY ri.billing_month DESC, h.hostel_name
                """).fetchall())

            self._send_json(200, {
                "hostel_summary": hostel_summary,
                "rooms": rooms,
                "allotments": allotments,
                "invoices": invoices,
                "unassigned_residents": unassigned_residents,
                "revenue_summary": revenue_summary,
            })
            return

        self._send_json(404, {"error": "Not found"})

    def do_POST(self):
        parsed = urlparse(self.path)
        try:
            data = self._read_json()
        except json.JSONDecodeError:
            self._send_json(400, {"error": "Invalid JSON"})
            return

        if parsed.path == "/api/allotments":
            try:
                resident_id = int(data.get("resident_id"))
                room_id = int(data.get("room_id"))
                bed_number = int(data.get("bed_number"))
            except (TypeError, ValueError):
                self._send_json(400, {"error": "Valid numeric resident_id, room_id, and bed_number are required"})
                return

            try:
                with get_conn() as conn:
                    room = conn.execute("""
                        SELECT r.room_id, r.status, rt.capacity, rt.monthly_rent, rt.security_deposit
                        FROM rooms r
                        JOIN room_types rt ON rt.room_type_id = r.room_type_id
                        WHERE r.room_id = ?
                    """, (room_id,)).fetchone()
                    if not room:
                        self._send_json(404, {"error": "Room not found"})
                        return
                    if room["status"] == "Maintenance":
                        self._send_json(409, {"error": "Room is currently under maintenance"})
                        return
                    if int(bed_number) < 1 or int(bed_number) > room["capacity"]:
                        self._send_json(400, {"error": f"Bed number must be between 1 and {room['capacity']}"})
                        return

                    conn.execute("""
                        INSERT INTO room_allotments (
                            resident_id, room_id, bed_number, check_in_date,
                            agreed_monthly_rent, security_deposit_paid, allotment_status, remarks
                        ) VALUES (?, ?, ?, DATE('now'), ?, ?, 'Active', ?)
                    """, (
                        resident_id, room_id, bed_number,
                        room["monthly_rent"], room["security_deposit"],
                        data.get("remarks", "Allotted via web portal")
                    ))
                    conn.execute("UPDATE residents SET status = 'Active' WHERE resident_id = ?", (resident_id,))
                self._send_json(201, {"message": "Room allotted successfully"})
            except sqlite3.IntegrityError as e:
                self._send_json(409, {"error": f"Constraint error: {e}"})
            return

        if parsed.path.startswith("/api/allotments/") and parsed.path.endswith("/vacate"):
            parts = parsed.path.strip("/").split("/")
            if len(parts) != 4:
                self._send_json(400, {"error": "Invalid allotment path"})
                return
            allotment_id = parts[2]
            with get_conn() as conn:
                row = conn.execute(
                    "SELECT resident_id FROM room_allotments WHERE allotment_id = ? AND allotment_status = 'Active'",
                    (allotment_id,)
                ).fetchone()
                if not row:
                    self._send_json(404, {"error": "Active allotment not found"})
                    return
                conn.execute("""
                    UPDATE room_allotments
                    SET allotment_status = 'Vacated', actual_check_out_date = DATE('now')
                    WHERE allotment_id = ?
                """, (allotment_id,))
                conn.execute("UPDATE residents SET status = 'Checked-Out' WHERE resident_id = ?", (row["resident_id"],))
            self._send_json(200, {"message": "Resident vacated successfully"})
            return

        if parsed.path == "/api/payments":
            invoice_id = data.get("invoice_id")
            amount_paid = data.get("amount_paid")
            payment_method = data.get("payment_method", "UPI")
            transaction_ref = data.get("transaction_ref") or None
            if not invoice_id or not amount_paid or float(amount_paid) <= 0:
                self._send_json(400, {"error": "Valid invoice_id and positive amount_paid are required"})
                return
            try:
                with get_conn() as conn:
                    inv = conn.execute("SELECT total_amount FROM rent_invoices WHERE invoice_id = ?", (invoice_id,)).fetchone()
                    if not inv:
                        self._send_json(404, {"error": "Invoice not found"})
                        return
                    conn.execute("""
                        INSERT INTO rent_payments (invoice_id, payment_date, amount_paid, payment_method, transaction_ref, received_by)
                        VALUES (?, DATE('now'), ?, ?, ?, 'Web Portal')
                    """, (invoice_id, float(amount_paid), payment_method, transaction_ref))

                    paid_row = conn.execute(
                        "SELECT COALESCE(SUM(amount_paid), 0) AS paid FROM rent_payments WHERE invoice_id = ?",
                        (invoice_id,)
                    ).fetchone()
                    new_status = "Paid" if round(paid_row["paid"], 2) >= round(inv["total_amount"], 2) else "Partially Paid"
                    conn.execute("UPDATE rent_invoices SET invoice_status = ? WHERE invoice_id = ?", (new_status, invoice_id))
                self._send_json(201, {"message": "Payment recorded", "invoice_status": new_status})
            except sqlite3.IntegrityError as e:
                self._send_json(409, {"error": f"Payment error: {e}"})
            return

        self._send_json(404, {"error": "Not found"})


if __name__ == "__main__":
    init_db_if_needed()
    port = 8080
    server = ThreadingHTTPServer(("127.0.0.1", port), HostelHandler)
    print(f"Hostel Management System running at http://127.0.0.1:{port}")
    server.serve_forever()
