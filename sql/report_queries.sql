-- Report and business queries for Student Dormitory Management System.
-- Run after sql/schema_mysql.sql.

USE student_dormitory_management;

-- 1. Total, occupied, idle, and unavailable beds for one building.
SET @building_code := 'A01';

SELECT
  building_code,
  building_name,
  total_beds,
  occupied_beds,
  idle_beds,
  unavailable_beds
FROM v_building_bed_statistics
WHERE building_code = @building_code;

-- 2. Occupancy rate for all buildings.
SELECT
  building_code,
  building_name,
  CONCAT(ROUND(occupancy_rate * 100, 2), '%') AS occupancy_rate
FROM v_building_bed_statistics
ORDER BY building_code;

-- 3. Maintenance request count and completion rate within a date range.
SET @start_date := '2026-05-01';
SET @end_date := '2026-06-30';

SELECT
  COUNT(*) AS request_count,
  SUM(CASE WHEN ms.status_code = 'completed' THEN 1 ELSE 0 END) AS completed_count,
  CONCAT(
    ROUND(
      SUM(CASE WHEN ms.status_code = 'completed' THEN 1 ELSE 0 END) / NULLIF(COUNT(*), 0) * 100,
      2
    ),
    '%'
  ) AS completion_rate
FROM maintenance_requests AS mr
JOIN maintenance_statuses AS ms ON ms.status_id = mr.status_id
WHERE mr.submitted_at >= @start_date
  AND mr.submitted_at < DATE_ADD(@end_date, INTERVAL 1 DAY);

-- 4. Visitor registration records within a date range.
SELECT
  registration_id,
  visitor_name,
  visitor_phone,
  student_no,
  visited_student_name,
  building_code,
  visit_reason,
  entry_time,
  leave_time,
  registered_by
FROM v_visitor_registration_detail
WHERE entry_time >= @start_date
  AND entry_time < DATE_ADD(@end_date, INTERVAL 1 DAY)
ORDER BY entry_time DESC;

-- 5. Accommodation history for one student.
SET @student_no := 'PB23110001';

SELECT
  record_id,
  student_no,
  student_name,
  building_code,
  room_no,
  bed_no,
  check_in_date,
  check_out_date,
  status,
  operator_name
FROM v_student_accommodation_history
WHERE student_no = @student_no
ORDER BY check_in_date DESC, record_id DESC;

-- 6. Current students in one room.
SET @room_id := 1;

SELECT
  building_code,
  room_no,
  bed_no,
  student_no,
  student_name,
  gender,
  college,
  major,
  class_name,
  check_in_date
FROM v_room_current_students
WHERE room_id = @room_id
ORDER BY bed_no;

-- 7. Available beds in a room through the required function.
SELECT
  @room_id AS room_id,
  fn_room_available_beds(@room_id) AS available_beds;

-- 8. Maintenance progress for one student.
SELECT
  request_id,
  student_no,
  student_name,
  location,
  maintenance_type,
  status_name,
  assigned_staff_name,
  submitted_at,
  handled_at,
  result
FROM v_maintenance_request_detail
WHERE student_no = @student_no
ORDER BY submitted_at DESC;

-- 9. Status change history for one maintenance request.
SET @request_id := 1;

SELECT
  h.history_id,
  h.request_id,
  old_s.status_name AS old_status,
  new_s.status_name AS new_status,
  h.changed_at,
  h.remark
FROM maintenance_status_history AS h
LEFT JOIN maintenance_statuses AS old_s ON old_s.status_id = h.old_status_id
JOIN maintenance_statuses AS new_s ON new_s.status_id = h.new_status_id
WHERE h.request_id = @request_id
ORDER BY h.changed_at, h.history_id;

-- 10. Attachments for a business record.
SELECT
  attachment_id,
  related_type,
  related_id,
  file_name,
  file_type,
  file_path,
  uploaded_at,
  remark
FROM attachments
WHERE related_type = 'maintenance_request'
  AND related_id = @request_id
ORDER BY uploaded_at;
