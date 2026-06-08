-- Student Dormitory Management System
-- MySQL 8.0 rebuild script.
-- It drops and recreates only the database named below.

DROP DATABASE IF EXISTS student_dormitory_management;
CREATE DATABASE student_dormitory_management
  DEFAULT CHARACTER SET utf8mb4
  DEFAULT COLLATE utf8mb4_0900_ai_ci;
USE student_dormitory_management;

SET NAMES utf8mb4;
SET FOREIGN_KEY_CHECKS = 0;

-- ---------------------------------------------------------------------
-- Core master data
-- ---------------------------------------------------------------------

CREATE TABLE students (
  student_no VARCHAR(20) NOT NULL,
  student_name VARCHAR(50) NOT NULL,
  gender ENUM('male', 'female') NOT NULL,
  phone VARCHAR(30),
  college VARCHAR(100),
  major VARCHAR(100),
  grade SMALLINT UNSIGNED,
  class_name VARCHAR(50),
  accommodation_status ENUM('not_checked_in', 'checked_in', 'checked_out', 'suspended')
    NOT NULL DEFAULT 'not_checked_in',
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (student_no),
  KEY idx_students_name (student_name),
  KEY idx_students_major_class (major, class_name),
  CONSTRAINT chk_students_grade CHECK (grade IS NULL OR grade BETWEEN 2000 AND 2100)
) ENGINE=InnoDB;

CREATE TABLE dorm_managers (
  manager_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  employee_no VARCHAR(30) NOT NULL,
  manager_name VARCHAR(50) NOT NULL,
  phone VARCHAR(30),
  work_status ENUM('active', 'inactive') NOT NULL DEFAULT 'active',
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (manager_id),
  UNIQUE KEY uk_dorm_managers_employee_no (employee_no),
  KEY idx_dorm_managers_name (manager_name)
) ENGINE=InnoDB;

CREATE TABLE maintenance_staff (
  staff_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  staff_no VARCHAR(30) NOT NULL,
  staff_name VARCHAR(50) NOT NULL,
  phone VARCHAR(30),
  specialty VARCHAR(100),
  work_status ENUM('available', 'busy', 'off_duty', 'inactive') NOT NULL DEFAULT 'available',
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (staff_id),
  UNIQUE KEY uk_maintenance_staff_no (staff_no),
  KEY idx_maintenance_staff_specialty (specialty)
) ENGINE=InnoDB;

CREATE TABLE users (
  user_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  username VARCHAR(50) NOT NULL,
  password_hash VARCHAR(255) NOT NULL,
  role ENUM('system_admin', 'dorm_manager', 'student', 'maintenance_staff') NOT NULL,
  related_id VARCHAR(64),
  is_active TINYINT(1) NOT NULL DEFAULT 1,
  last_login_at DATETIME,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (user_id),
  UNIQUE KEY uk_users_username (username),
  KEY idx_users_role (role, is_active)
) ENGINE=InnoDB;

CREATE TABLE apartment_buildings (
  building_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  building_code VARCHAR(30) NOT NULL,
  building_name VARCHAR(100) NOT NULL,
  location VARCHAR(200),
  floors SMALLINT UNSIGNED NOT NULL,
  gender_type ENUM('male', 'female', 'mixed') NOT NULL DEFAULT 'mixed',
  total_rooms INT UNSIGNED NOT NULL DEFAULT 0,
  status ENUM('normal', 'disabled') NOT NULL DEFAULT 'normal',
  remark VARCHAR(500),
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (building_id),
  UNIQUE KEY uk_apartment_buildings_code (building_code),
  KEY idx_apartment_buildings_gender_status (gender_type, status),
  CONSTRAINT chk_apartment_buildings_floors CHECK (floors > 0)
) ENGINE=InnoDB;

CREATE TABLE building_manager_assignments (
  building_id BIGINT UNSIGNED NOT NULL,
  manager_id BIGINT UNSIGNED NOT NULL,
  assigned_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (building_id, manager_id),
  CONSTRAINT fk_bma_building
    FOREIGN KEY (building_id) REFERENCES apartment_buildings (building_id)
    ON UPDATE CASCADE ON DELETE CASCADE,
  CONSTRAINT fk_bma_manager
    FOREIGN KEY (manager_id) REFERENCES dorm_managers (manager_id)
    ON UPDATE CASCADE ON DELETE RESTRICT
) ENGINE=InnoDB;

CREATE TABLE rooms (
  room_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  building_id BIGINT UNSIGNED NOT NULL,
  room_no VARCHAR(30) NOT NULL,
  floor SMALLINT UNSIGNED NOT NULL,
  room_type VARCHAR(50),
  capacity SMALLINT UNSIGNED NOT NULL,
  current_occupancy SMALLINT UNSIGNED NOT NULL DEFAULT 0,
  status ENUM('normal', 'full', 'maintenance', 'disabled') NOT NULL DEFAULT 'normal',
  remark VARCHAR(500),
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (room_id),
  UNIQUE KEY uk_rooms_building_room_no (building_id, room_no),
  KEY idx_rooms_building_floor (building_id, floor),
  KEY idx_rooms_status (status),
  CONSTRAINT fk_rooms_building
    FOREIGN KEY (building_id) REFERENCES apartment_buildings (building_id)
    ON UPDATE CASCADE ON DELETE RESTRICT,
  CONSTRAINT chk_rooms_capacity CHECK (capacity > 0),
  CONSTRAINT chk_rooms_current_occupancy CHECK (current_occupancy <= capacity)
) ENGINE=InnoDB;

CREATE TABLE beds (
  bed_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  room_id BIGINT UNSIGNED NOT NULL,
  bed_no VARCHAR(30) NOT NULL,
  status ENUM('idle', 'occupied', 'maintenance', 'disabled') NOT NULL DEFAULT 'idle',
  remark VARCHAR(500),
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (bed_id),
  UNIQUE KEY uk_beds_room_bed_no (room_id, bed_no),
  KEY idx_beds_room_status (room_id, status),
  CONSTRAINT fk_beds_room
    FOREIGN KEY (room_id) REFERENCES rooms (room_id)
    ON UPDATE CASCADE ON DELETE RESTRICT
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- Business records
-- ---------------------------------------------------------------------

CREATE TABLE accommodation_records (
  record_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  student_no VARCHAR(20) NOT NULL,
  bed_id BIGINT UNSIGNED NOT NULL,
  check_in_date DATE NOT NULL,
  check_out_date DATE,
  status ENUM('active', 'checked_out', 'transferred', 'cancelled') NOT NULL DEFAULT 'active',
  operator_manager_id BIGINT UNSIGNED,
  remark VARCHAR(500),
  active_student_no VARCHAR(20)
    GENERATED ALWAYS AS (CASE WHEN status = 'active' THEN student_no ELSE NULL END) STORED,
  active_bed_id BIGINT UNSIGNED
    GENERATED ALWAYS AS (CASE WHEN status = 'active' THEN bed_id ELSE NULL END) STORED,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (record_id),
  UNIQUE KEY uk_accommodation_active_student (active_student_no),
  UNIQUE KEY uk_accommodation_active_bed (active_bed_id),
  KEY idx_accommodation_student_date (student_no, check_in_date),
  KEY idx_accommodation_bed_status (bed_id, status),
  CONSTRAINT fk_accommodation_student
    FOREIGN KEY (student_no) REFERENCES students (student_no)
    ON UPDATE RESTRICT ON DELETE RESTRICT,
  CONSTRAINT fk_accommodation_bed
    FOREIGN KEY (bed_id) REFERENCES beds (bed_id)
    ON UPDATE RESTRICT ON DELETE RESTRICT,
  CONSTRAINT fk_accommodation_operator
    FOREIGN KEY (operator_manager_id) REFERENCES dorm_managers (manager_id)
    ON UPDATE RESTRICT ON DELETE SET NULL,
  CONSTRAINT chk_accommodation_dates
    CHECK (check_out_date IS NULL OR check_out_date >= check_in_date)
) ENGINE=InnoDB;

CREATE TABLE maintenance_statuses (
  status_id TINYINT UNSIGNED NOT NULL AUTO_INCREMENT,
  status_code VARCHAR(30) NOT NULL,
  status_name VARCHAR(50) NOT NULL,
  sort_order SMALLINT UNSIGNED NOT NULL,
  is_terminal TINYINT(1) NOT NULL DEFAULT 0,
  PRIMARY KEY (status_id),
  UNIQUE KEY uk_maintenance_status_code (status_code),
  UNIQUE KEY uk_maintenance_status_sort_order (sort_order)
) ENGINE=InnoDB;

CREATE TABLE maintenance_requests (
  request_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  student_no VARCHAR(20) NOT NULL,
  room_id BIGINT UNSIGNED,
  location VARCHAR(200) NOT NULL,
  maintenance_type VARCHAR(80) NOT NULL,
  description TEXT NOT NULL,
  submitted_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  status_id TINYINT UNSIGNED NOT NULL,
  auditor_manager_id BIGINT UNSIGNED,
  assigned_staff_id BIGINT UNSIGNED,
  handled_at DATETIME,
  result TEXT,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (request_id),
  KEY idx_maintenance_student_time (student_no, submitted_at),
  KEY idx_maintenance_status_time (status_id, submitted_at),
  KEY idx_maintenance_staff_status (assigned_staff_id, status_id),
  CONSTRAINT fk_maintenance_student
    FOREIGN KEY (student_no) REFERENCES students (student_no)
    ON UPDATE CASCADE ON DELETE RESTRICT,
  CONSTRAINT fk_maintenance_room
    FOREIGN KEY (room_id) REFERENCES rooms (room_id)
    ON UPDATE CASCADE ON DELETE SET NULL,
  CONSTRAINT fk_maintenance_status
    FOREIGN KEY (status_id) REFERENCES maintenance_statuses (status_id)
    ON UPDATE CASCADE ON DELETE RESTRICT,
  CONSTRAINT fk_maintenance_auditor
    FOREIGN KEY (auditor_manager_id) REFERENCES dorm_managers (manager_id)
    ON UPDATE CASCADE ON DELETE SET NULL,
  CONSTRAINT fk_maintenance_staff
    FOREIGN KEY (assigned_staff_id) REFERENCES maintenance_staff (staff_id)
    ON UPDATE CASCADE ON DELETE SET NULL
) ENGINE=InnoDB;

CREATE TABLE maintenance_status_history (
  history_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  request_id BIGINT UNSIGNED NOT NULL,
  old_status_id TINYINT UNSIGNED,
  new_status_id TINYINT UNSIGNED NOT NULL,
  changed_by_user_id BIGINT UNSIGNED,
  changed_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  remark VARCHAR(500),
  PRIMARY KEY (history_id),
  KEY idx_maintenance_history_request_time (request_id, changed_at),
  CONSTRAINT fk_msh_request
    FOREIGN KEY (request_id) REFERENCES maintenance_requests (request_id)
    ON UPDATE CASCADE ON DELETE CASCADE,
  CONSTRAINT fk_msh_old_status
    FOREIGN KEY (old_status_id) REFERENCES maintenance_statuses (status_id)
    ON UPDATE CASCADE ON DELETE SET NULL,
  CONSTRAINT fk_msh_new_status
    FOREIGN KEY (new_status_id) REFERENCES maintenance_statuses (status_id)
    ON UPDATE CASCADE ON DELETE RESTRICT,
  CONSTRAINT fk_msh_user
    FOREIGN KEY (changed_by_user_id) REFERENCES users (user_id)
    ON UPDATE CASCADE ON DELETE SET NULL
) ENGINE=InnoDB;

CREATE TABLE visitors (
  visitor_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  visitor_name VARCHAR(50) NOT NULL,
  gender ENUM('male', 'female', 'unknown') NOT NULL DEFAULT 'unknown',
  phone VARCHAR(30),
  id_number VARCHAR(60),
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (visitor_id),
  UNIQUE KEY uk_visitors_id_number (id_number),
  KEY idx_visitors_name_phone (visitor_name, phone)
) ENGINE=InnoDB;

CREATE TABLE visitor_registrations (
  registration_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  visitor_id BIGINT UNSIGNED NOT NULL,
  student_no VARCHAR(20) NOT NULL,
  building_id BIGINT UNSIGNED NOT NULL,
  visit_reason VARCHAR(300) NOT NULL,
  entry_time DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  leave_time DATETIME,
  registered_by_manager_id BIGINT UNSIGNED,
  remark VARCHAR(500),
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (registration_id),
  KEY idx_visitor_registrations_student_time (student_no, entry_time),
  KEY idx_visitor_registrations_building_time (building_id, entry_time),
  KEY idx_visitor_registrations_visitor_time (visitor_id, entry_time),
  CONSTRAINT fk_vr_visitor
    FOREIGN KEY (visitor_id) REFERENCES visitors (visitor_id)
    ON UPDATE CASCADE ON DELETE RESTRICT,
  CONSTRAINT fk_vr_student
    FOREIGN KEY (student_no) REFERENCES students (student_no)
    ON UPDATE CASCADE ON DELETE RESTRICT,
  CONSTRAINT fk_vr_building
    FOREIGN KEY (building_id) REFERENCES apartment_buildings (building_id)
    ON UPDATE CASCADE ON DELETE RESTRICT,
  CONSTRAINT fk_vr_manager
    FOREIGN KEY (registered_by_manager_id) REFERENCES dorm_managers (manager_id)
    ON UPDATE CASCADE ON DELETE SET NULL,
  CONSTRAINT chk_visitor_registration_time
    CHECK (leave_time IS NULL OR leave_time >= entry_time)
) ENGINE=InnoDB;

CREATE TABLE attachments (
  attachment_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  related_type ENUM('maintenance_request', 'accommodation_record', 'check_out_request', 'visitor_registration', 'other')
    NOT NULL,
  related_id BIGINT UNSIGNED NOT NULL,
  file_name VARCHAR(255) NOT NULL,
  file_type ENUM('image', 'video', 'document', 'other') NOT NULL,
  file_path VARCHAR(500) NOT NULL,
  uploaded_by_user_id BIGINT UNSIGNED,
  uploaded_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  remark VARCHAR(500),
  PRIMARY KEY (attachment_id),
  KEY idx_attachments_related (related_type, related_id),
  KEY idx_attachments_uploader_time (uploaded_by_user_id, uploaded_at),
  CONSTRAINT fk_attachments_uploader
    FOREIGN KEY (uploaded_by_user_id) REFERENCES users (user_id)
    ON UPDATE CASCADE ON DELETE SET NULL
) ENGINE=InnoDB;

CREATE TABLE operation_logs (
  log_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  user_id BIGINT UNSIGNED,
  operation_type VARCHAR(50) NOT NULL,
  object_type VARCHAR(50) NOT NULL,
  object_id VARCHAR(64),
  operated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  content VARCHAR(1000) NOT NULL,
  PRIMARY KEY (log_id),
  KEY idx_operation_logs_user_time (user_id, operated_at),
  KEY idx_operation_logs_object_time (object_type, object_id, operated_at),
  CONSTRAINT fk_operation_logs_user
    FOREIGN KEY (user_id) REFERENCES users (user_id)
    ON UPDATE CASCADE ON DELETE SET NULL
) ENGINE=InnoDB;

SET FOREIGN_KEY_CHECKS = 1;

-- ---------------------------------------------------------------------
-- Dictionary data
-- ---------------------------------------------------------------------

INSERT INTO maintenance_statuses (status_code, status_name, sort_order, is_terminal) VALUES
  ('pending_review', 'Pending Review', 10, 0),
  ('accepted', 'Accepted', 20, 0),
  ('in_progress', 'In Progress', 30, 0),
  ('completed', 'Completed', 40, 1),
  ('cancelled', 'Cancelled', 50, 1);

-- ---------------------------------------------------------------------
-- Views
-- ---------------------------------------------------------------------

CREATE OR REPLACE VIEW v_building_bed_statistics AS
SELECT
  ab.building_id,
  ab.building_code,
  ab.building_name,
  ab.gender_type,
  COUNT(b.bed_id) AS total_beds,
  SUM(CASE WHEN b.status = 'occupied' THEN 1 ELSE 0 END) AS occupied_beds,
  SUM(CASE WHEN b.status = 'idle' THEN 1 ELSE 0 END) AS idle_beds,
  SUM(CASE WHEN b.status IN ('maintenance', 'disabled') THEN 1 ELSE 0 END) AS unavailable_beds,
  ROUND(
    SUM(CASE WHEN b.status = 'occupied' THEN 1 ELSE 0 END) / NULLIF(COUNT(b.bed_id), 0),
    4
  ) AS occupancy_rate
FROM apartment_buildings AS ab
LEFT JOIN rooms AS r ON r.building_id = ab.building_id
LEFT JOIN beds AS b ON b.room_id = r.room_id
GROUP BY ab.building_id, ab.building_code, ab.building_name, ab.gender_type;

CREATE OR REPLACE VIEW v_room_bed_statistics AS
SELECT
  r.room_id,
  ab.building_code,
  ab.building_name,
  r.room_no,
  r.floor,
  r.room_type,
  r.capacity,
  r.current_occupancy,
  r.status AS room_status,
  COUNT(b.bed_id) AS total_beds,
  SUM(CASE WHEN b.status = 'idle' THEN 1 ELSE 0 END) AS idle_beds,
  SUM(CASE WHEN b.status = 'occupied' THEN 1 ELSE 0 END) AS occupied_beds
FROM rooms AS r
JOIN apartment_buildings AS ab ON ab.building_id = r.building_id
LEFT JOIN beds AS b ON b.room_id = r.room_id
GROUP BY
  r.room_id, ab.building_code, ab.building_name, r.room_no, r.floor,
  r.room_type, r.capacity, r.current_occupancy, r.status;

CREATE OR REPLACE VIEW v_room_current_students AS
SELECT
  r.room_id,
  ab.building_code,
  ab.building_name,
  r.room_no,
  b.bed_no,
  s.student_no,
  s.student_name,
  s.gender,
  s.college,
  s.major,
  s.class_name,
  ar.check_in_date
FROM accommodation_records AS ar
JOIN beds AS b ON b.bed_id = ar.bed_id
JOIN rooms AS r ON r.room_id = b.room_id
JOIN apartment_buildings AS ab ON ab.building_id = r.building_id
JOIN students AS s ON s.student_no = ar.student_no
WHERE ar.status = 'active';

CREATE OR REPLACE VIEW v_student_accommodation_history AS
SELECT
  ar.record_id,
  s.student_no,
  s.student_name,
  ab.building_code,
  ab.building_name,
  r.room_no,
  b.bed_no,
  ar.check_in_date,
  ar.check_out_date,
  ar.status,
  dm.manager_name AS operator_name
FROM accommodation_records AS ar
JOIN students AS s ON s.student_no = ar.student_no
JOIN beds AS b ON b.bed_id = ar.bed_id
JOIN rooms AS r ON r.room_id = b.room_id
JOIN apartment_buildings AS ab ON ab.building_id = r.building_id
LEFT JOIN dorm_managers AS dm ON dm.manager_id = ar.operator_manager_id;

CREATE OR REPLACE VIEW v_maintenance_request_detail AS
SELECT
  mr.request_id,
  s.student_no,
  s.student_name,
  mr.location,
  mr.maintenance_type,
  mr.description,
  mr.submitted_at,
  ms.status_code,
  ms.status_name,
  dm.manager_name AS auditor_name,
  st.staff_name AS assigned_staff_name,
  mr.handled_at,
  mr.result
FROM maintenance_requests AS mr
JOIN students AS s ON s.student_no = mr.student_no
JOIN maintenance_statuses AS ms ON ms.status_id = mr.status_id
LEFT JOIN dorm_managers AS dm ON dm.manager_id = mr.auditor_manager_id
LEFT JOIN maintenance_staff AS st ON st.staff_id = mr.assigned_staff_id;

CREATE OR REPLACE VIEW v_visitor_registration_detail AS
SELECT
  vr.registration_id,
  v.visitor_name,
  v.gender AS visitor_gender,
  v.phone AS visitor_phone,
  v.id_number,
  s.student_no,
  s.student_name AS visited_student_name,
  ab.building_code,
  ab.building_name,
  vr.visit_reason,
  vr.entry_time,
  vr.leave_time,
  dm.manager_name AS registered_by
FROM visitor_registrations AS vr
JOIN visitors AS v ON v.visitor_id = vr.visitor_id
JOIN students AS s ON s.student_no = vr.student_no
JOIN apartment_buildings AS ab ON ab.building_id = vr.building_id
LEFT JOIN dorm_managers AS dm ON dm.manager_id = vr.registered_by_manager_id;

-- ---------------------------------------------------------------------
-- Functions, procedures, triggers
-- ---------------------------------------------------------------------

DELIMITER $$

CREATE FUNCTION fn_room_available_beds(p_room_id BIGINT UNSIGNED)
RETURNS INT
READS SQL DATA
BEGIN
  DECLARE v_count INT DEFAULT 0;

  SELECT COUNT(*)
    INTO v_count
  FROM beds
  WHERE room_id = p_room_id
    AND status = 'idle';

  RETURN v_count;
END$$

CREATE FUNCTION fn_building_occupancy_rate(p_building_id BIGINT UNSIGNED)
RETURNS DECIMAL(8,4)
READS SQL DATA
BEGIN
  DECLARE v_rate DECIMAL(8,4) DEFAULT 0.0000;

  SELECT COALESCE(
      ROUND(SUM(CASE WHEN b.status = 'occupied' THEN 1 ELSE 0 END) / NULLIF(COUNT(b.bed_id), 0), 4),
      0.0000
    )
    INTO v_rate
  FROM apartment_buildings AS ab
  LEFT JOIN rooms AS r ON r.building_id = ab.building_id
  LEFT JOIN beds AS b ON b.room_id = r.room_id
  WHERE ab.building_id = p_building_id;

  RETURN v_rate;
END$$

CREATE PROCEDURE sp_student_check_in(
  IN p_student_no VARCHAR(20),
  IN p_bed_id BIGINT UNSIGNED,
  IN p_check_in_date DATE,
  IN p_operator_manager_id BIGINT UNSIGNED
)
BEGIN
  DECLARE v_student_gender VARCHAR(10);
  DECLARE v_active_count INT DEFAULT 0;
  DECLARE v_bed_status VARCHAR(20);
  DECLARE v_room_status VARCHAR(20);
  DECLARE v_room_capacity INT;
  DECLARE v_room_occupancy INT;
  DECLARE v_building_gender VARCHAR(10);
  DECLARE v_not_found TINYINT DEFAULT 0;

  DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_not_found = 1;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  START TRANSACTION;

  SET v_not_found = 0;
  SELECT gender
    INTO v_student_gender
  FROM students
  WHERE student_no = p_student_no
  FOR UPDATE;

  IF v_not_found = 1 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'student does not exist';
  END IF;

  SELECT COUNT(*)
    INTO v_active_count
  FROM accommodation_records
  WHERE student_no = p_student_no
    AND status = 'active';

  IF v_active_count > 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'student already has an active accommodation record';
  END IF;

  SET v_not_found = 0;
  SELECT b.status, r.status, r.capacity, r.current_occupancy, ab.gender_type
    INTO v_bed_status, v_room_status, v_room_capacity, v_room_occupancy, v_building_gender
  FROM beds AS b
  JOIN rooms AS r ON r.room_id = b.room_id
  JOIN apartment_buildings AS ab ON ab.building_id = r.building_id
  WHERE b.bed_id = p_bed_id
  FOR UPDATE;

  IF v_not_found = 1 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'bed does not exist';
  END IF;

  IF v_bed_status <> 'idle' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'bed is not idle';
  END IF;

  IF v_room_status <> 'normal' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'room is not available';
  END IF;

  IF v_room_occupancy >= v_room_capacity THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'room is full';
  END IF;

  IF v_building_gender <> 'mixed' AND v_building_gender <> v_student_gender THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'student gender does not match building type';
  END IF;

  INSERT INTO accommodation_records (
    student_no, bed_id, check_in_date, status, operator_manager_id
  ) VALUES (
    p_student_no, p_bed_id, COALESCE(p_check_in_date, CURRENT_DATE), 'active', p_operator_manager_id
  );

  COMMIT;
END$$

CREATE PROCEDURE sp_student_check_out(
  IN p_student_no VARCHAR(20),
  IN p_check_out_date DATE,
  IN p_operator_manager_id BIGINT UNSIGNED
)
BEGIN
  DECLARE v_record_id BIGINT UNSIGNED;
  DECLARE v_not_found TINYINT DEFAULT 0;

  DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_not_found = 1;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  START TRANSACTION;

  SELECT record_id
    INTO v_record_id
  FROM accommodation_records
  WHERE student_no = p_student_no
    AND status = 'active'
  ORDER BY check_in_date DESC, record_id DESC
  LIMIT 1
  FOR UPDATE;

  IF v_not_found = 1 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'active accommodation record does not exist';
  END IF;

  UPDATE accommodation_records
  SET status = 'checked_out',
      check_out_date = COALESCE(p_check_out_date, CURRENT_DATE),
      operator_manager_id = p_operator_manager_id
  WHERE record_id = v_record_id;

  COMMIT;
END$$

CREATE PROCEDURE sp_transfer_student(
  IN p_student_no VARCHAR(20),
  IN p_new_bed_id BIGINT UNSIGNED,
  IN p_transfer_date DATE,
  IN p_operator_manager_id BIGINT UNSIGNED
)
BEGIN
  DECLARE v_old_record_id BIGINT UNSIGNED;
  DECLARE v_student_gender VARCHAR(10);
  DECLARE v_bed_status VARCHAR(20);
  DECLARE v_room_status VARCHAR(20);
  DECLARE v_room_capacity INT;
  DECLARE v_room_occupancy INT;
  DECLARE v_building_gender VARCHAR(10);
  DECLARE v_not_found TINYINT DEFAULT 0;

  DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_not_found = 1;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  START TRANSACTION;

  SET v_not_found = 0;
  SELECT ar.record_id, s.gender
    INTO v_old_record_id, v_student_gender
  FROM accommodation_records AS ar
  JOIN students AS s ON s.student_no = ar.student_no
  WHERE ar.student_no = p_student_no
    AND ar.status = 'active'
  ORDER BY ar.check_in_date DESC, ar.record_id DESC
  LIMIT 1
  FOR UPDATE;

  IF v_not_found = 1 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'active accommodation record does not exist';
  END IF;

  SET v_not_found = 0;
  SELECT b.status, r.status, r.capacity, r.current_occupancy, ab.gender_type
    INTO v_bed_status, v_room_status, v_room_capacity, v_room_occupancy, v_building_gender
  FROM beds AS b
  JOIN rooms AS r ON r.room_id = b.room_id
  JOIN apartment_buildings AS ab ON ab.building_id = r.building_id
  WHERE b.bed_id = p_new_bed_id
  FOR UPDATE;

  IF v_not_found = 1 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'new bed does not exist';
  END IF;

  IF v_bed_status <> 'idle' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'new bed is not idle';
  END IF;

  IF v_room_status <> 'normal' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'new room is not available';
  END IF;

  IF v_room_occupancy >= v_room_capacity THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'new room is full';
  END IF;

  IF v_building_gender <> 'mixed' AND v_building_gender <> v_student_gender THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'student gender does not match new building type';
  END IF;

  UPDATE accommodation_records
  SET status = 'transferred',
      check_out_date = COALESCE(p_transfer_date, CURRENT_DATE),
      operator_manager_id = p_operator_manager_id
  WHERE record_id = v_old_record_id;

  INSERT INTO accommodation_records (
    student_no, bed_id, check_in_date, status, operator_manager_id
  ) VALUES (
    p_student_no, p_new_bed_id, COALESCE(p_transfer_date, CURRENT_DATE), 'active', p_operator_manager_id
  );

  COMMIT;
END$$

CREATE PROCEDURE sp_auto_assign_bed(
  IN p_student_no VARCHAR(20),
  IN p_operator_manager_id BIGINT UNSIGNED,
  OUT p_assigned_bed_id BIGINT UNSIGNED,
  OUT p_record_id BIGINT UNSIGNED
)
BEGIN
  DECLARE v_student_gender VARCHAR(10);
  DECLARE v_active_count INT DEFAULT 0;
  DECLARE v_not_found TINYINT DEFAULT 0;

  DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_not_found = 1;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  START TRANSACTION;

  SET p_assigned_bed_id = NULL;
  SET p_record_id = NULL;

  SET v_not_found = 0;
  SELECT gender
    INTO v_student_gender
  FROM students
  WHERE student_no = p_student_no
  FOR UPDATE;

  IF v_not_found = 1 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'student does not exist';
  END IF;

  SELECT COUNT(*)
    INTO v_active_count
  FROM accommodation_records
  WHERE student_no = p_student_no
    AND status = 'active';

  IF v_active_count > 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'student already has an active accommodation record';
  END IF;

  SET v_not_found = 0;
  SELECT b.bed_id
    INTO p_assigned_bed_id
  FROM beds AS b
  JOIN rooms AS r ON r.room_id = b.room_id
  JOIN apartment_buildings AS ab ON ab.building_id = r.building_id
  WHERE b.status = 'idle'
    AND r.status = 'normal'
    AND ab.status = 'normal'
    AND r.current_occupancy < r.capacity
    AND (ab.gender_type = 'mixed' OR ab.gender_type = v_student_gender)
  ORDER BY ab.building_code, r.floor, r.room_no, b.bed_no
  LIMIT 1
  FOR UPDATE;

  IF v_not_found = 1 OR p_assigned_bed_id IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'no suitable idle bed found';
  END IF;

  INSERT INTO accommodation_records (
    student_no, bed_id, check_in_date, status, operator_manager_id
  ) VALUES (
    p_student_no, p_assigned_bed_id, CURRENT_DATE, 'active', p_operator_manager_id
  );

  SET p_record_id = LAST_INSERT_ID();

  COMMIT;
END$$

CREATE PROCEDURE sp_submit_maintenance_request(
  IN p_student_no VARCHAR(20),
  IN p_room_id BIGINT UNSIGNED,
  IN p_location VARCHAR(200),
  IN p_maintenance_type VARCHAR(80),
  IN p_description TEXT,
  OUT p_request_id BIGINT UNSIGNED
)
BEGIN
  DECLARE v_status_id TINYINT UNSIGNED;

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  START TRANSACTION;

  SELECT status_id
    INTO v_status_id
  FROM maintenance_statuses
  WHERE status_code = 'pending_review';

  INSERT INTO maintenance_requests (
    student_no, room_id, location, maintenance_type, description, status_id
  ) VALUES (
    p_student_no, p_room_id, p_location, p_maintenance_type, p_description, v_status_id
  );

  SET p_request_id = LAST_INSERT_ID();

  COMMIT;
END$$

CREATE PROCEDURE sp_assign_maintenance_request(
  IN p_request_id BIGINT UNSIGNED,
  IN p_staff_id BIGINT UNSIGNED,
  IN p_manager_id BIGINT UNSIGNED
)
BEGIN
  DECLARE v_status_id TINYINT UNSIGNED;

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  START TRANSACTION;

  SELECT status_id
    INTO v_status_id
  FROM maintenance_statuses
  WHERE status_code = 'accepted';

  UPDATE maintenance_requests
  SET status_id = v_status_id,
      assigned_staff_id = p_staff_id,
      auditor_manager_id = p_manager_id
  WHERE request_id = p_request_id;

  IF ROW_COUNT() = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'maintenance request does not exist';
  END IF;

  COMMIT;
END$$

CREATE PROCEDURE sp_finish_maintenance_request(
  IN p_request_id BIGINT UNSIGNED,
  IN p_result TEXT,
  IN p_staff_id BIGINT UNSIGNED
)
BEGIN
  DECLARE v_status_id TINYINT UNSIGNED;

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  START TRANSACTION;

  SELECT status_id
    INTO v_status_id
  FROM maintenance_statuses
  WHERE status_code = 'completed';

  UPDATE maintenance_requests
  SET status_id = v_status_id,
      assigned_staff_id = COALESCE(assigned_staff_id, p_staff_id),
      handled_at = CURRENT_TIMESTAMP,
      result = p_result
  WHERE request_id = p_request_id;

  IF ROW_COUNT() = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'maintenance request does not exist';
  END IF;

  COMMIT;
END$$

CREATE PROCEDURE sp_register_visitor_entry(
  IN p_visitor_name VARCHAR(50),
  IN p_gender VARCHAR(10),
  IN p_phone VARCHAR(30),
  IN p_id_number VARCHAR(60),
  IN p_student_no VARCHAR(20),
  IN p_building_id BIGINT UNSIGNED,
  IN p_visit_reason VARCHAR(300),
  IN p_manager_id BIGINT UNSIGNED,
  OUT p_registration_id BIGINT UNSIGNED
)
BEGIN
  DECLARE v_visitor_id BIGINT UNSIGNED DEFAULT 0;

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  START TRANSACTION;

  SELECT COALESCE((
    SELECT visitor_id
    FROM visitors
    WHERE p_id_number IS NOT NULL
      AND id_number = p_id_number
    LIMIT 1
  ), 0)
    INTO v_visitor_id;

  IF v_visitor_id = 0 THEN
    INSERT INTO visitors (visitor_name, gender, phone, id_number)
    VALUES (
      p_visitor_name,
      CASE WHEN p_gender IN ('male', 'female') THEN p_gender ELSE 'unknown' END,
      p_phone,
      p_id_number
    );
    SET v_visitor_id = LAST_INSERT_ID();
  ELSE
    UPDATE visitors
    SET visitor_name = p_visitor_name,
        gender = CASE WHEN p_gender IN ('male', 'female') THEN p_gender ELSE gender END,
        phone = COALESCE(p_phone, phone)
    WHERE visitor_id = v_visitor_id;
  END IF;

  INSERT INTO visitor_registrations (
    visitor_id, student_no, building_id, visit_reason, entry_time, registered_by_manager_id
  ) VALUES (
    v_visitor_id, p_student_no, p_building_id, p_visit_reason, CURRENT_TIMESTAMP, p_manager_id
  );

  SET p_registration_id = LAST_INSERT_ID();

  COMMIT;
END$$

CREATE PROCEDURE sp_register_visitor_leave(
  IN p_registration_id BIGINT UNSIGNED,
  IN p_leave_time DATETIME
)
BEGIN
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  START TRANSACTION;

  UPDATE visitor_registrations
  SET leave_time = COALESCE(p_leave_time, CURRENT_TIMESTAMP)
  WHERE registration_id = p_registration_id
    AND leave_time IS NULL;

  IF ROW_COUNT() = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'open visitor registration does not exist';
  END IF;

  COMMIT;
END$$

CREATE TRIGGER trg_accommodation_before_insert
BEFORE INSERT ON accommodation_records
FOR EACH ROW
BEGIN
  DECLARE v_bed_exists INT DEFAULT 0;
  DECLARE v_bed_status VARCHAR(20);
  DECLARE v_room_status VARCHAR(20);
  DECLARE v_room_capacity INT;
  DECLARE v_room_occupancy INT;

  IF NEW.check_in_date IS NULL THEN
    SET NEW.check_in_date = CURRENT_DATE;
  END IF;

  IF NEW.status = 'active' THEN
    SELECT COUNT(*)
      INTO v_bed_exists
    FROM beds
    WHERE bed_id = NEW.bed_id;

    IF v_bed_exists = 0 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'bed does not exist';
    END IF;

    SELECT b.status, r.status, r.capacity, r.current_occupancy
      INTO v_bed_status, v_room_status, v_room_capacity, v_room_occupancy
    FROM beds AS b
    JOIN rooms AS r ON r.room_id = b.room_id
    WHERE b.bed_id = NEW.bed_id;

    IF v_bed_status <> 'idle' THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'bed is not idle';
    END IF;

    IF v_room_status <> 'normal' THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'room is not available';
    END IF;

    IF v_room_occupancy >= v_room_capacity THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'room is full';
    END IF;
  END IF;
END$$

CREATE TRIGGER trg_accommodation_before_update
BEFORE UPDATE ON accommodation_records
FOR EACH ROW
BEGIN
  IF OLD.status <> 'active' AND NEW.status = 'active' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'inactive accommodation record cannot be reactivated';
  END IF;

  IF OLD.status = 'active' AND NEW.status <> 'active' AND NEW.check_out_date IS NULL THEN
    SET NEW.check_out_date = CURRENT_DATE;
  END IF;

  IF NEW.check_out_date IS NOT NULL AND NEW.check_out_date < NEW.check_in_date THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'check_out_date cannot be earlier than check_in_date';
  END IF;
END$$

CREATE TRIGGER trg_accommodation_after_insert
AFTER INSERT ON accommodation_records
FOR EACH ROW
BEGIN
  IF NEW.status = 'active' THEN
    UPDATE beds
    SET status = 'occupied'
    WHERE bed_id = NEW.bed_id;

    UPDATE rooms AS r
    JOIN beds AS b ON b.room_id = r.room_id
    SET r.current_occupancy = (
          SELECT COUNT(*)
          FROM beds AS b2
          WHERE b2.room_id = r.room_id
            AND b2.status = 'occupied'
        ),
        r.status = CASE
          WHEN (
            SELECT COUNT(*)
            FROM beds AS b3
            WHERE b3.room_id = r.room_id
              AND b3.status = 'occupied'
          ) >= r.capacity THEN 'full'
          ELSE 'normal'
        END
    WHERE b.bed_id = NEW.bed_id;

    UPDATE students
    SET accommodation_status = 'checked_in'
    WHERE student_no = NEW.student_no;

    INSERT INTO operation_logs (operation_type, object_type, object_id, content)
    VALUES ('CHECK_IN', 'accommodation_record', CAST(NEW.record_id AS CHAR), 'student checked in');
  END IF;
END$$

CREATE TRIGGER trg_accommodation_after_update
AFTER UPDATE ON accommodation_records
FOR EACH ROW
BEGIN
  IF OLD.status = 'active' AND NEW.status <> 'active' THEN
    UPDATE beds
    SET status = 'idle'
    WHERE bed_id = OLD.bed_id;

    UPDATE rooms AS r
    JOIN beds AS b ON b.room_id = r.room_id
    SET r.current_occupancy = (
          SELECT COUNT(*)
          FROM beds AS b2
          WHERE b2.room_id = r.room_id
            AND b2.status = 'occupied'
        ),
        r.status = CASE
          WHEN r.status = 'disabled' THEN 'disabled'
          WHEN r.status = 'maintenance' THEN 'maintenance'
          WHEN (
            SELECT COUNT(*)
            FROM beds AS b3
            WHERE b3.room_id = r.room_id
              AND b3.status = 'occupied'
          ) >= r.capacity THEN 'full'
          ELSE 'normal'
        END
    WHERE b.bed_id = OLD.bed_id;

    IF NOT EXISTS (
      SELECT 1
      FROM accommodation_records
      WHERE student_no = NEW.student_no
        AND status = 'active'
    ) THEN
      UPDATE students
      SET accommodation_status = 'checked_out'
      WHERE student_no = NEW.student_no;
    END IF;

    INSERT INTO operation_logs (operation_type, object_type, object_id, content)
    VALUES (
      CASE WHEN NEW.status = 'transferred' THEN 'TRANSFER_OUT' ELSE 'CHECK_OUT' END,
      'accommodation_record',
      CAST(NEW.record_id AS CHAR),
      CONCAT('accommodation status changed from ', OLD.status, ' to ', NEW.status)
    );
  END IF;
END$$

CREATE TRIGGER trg_maintenance_after_insert
AFTER INSERT ON maintenance_requests
FOR EACH ROW
BEGIN
  INSERT INTO maintenance_status_history (
    request_id, old_status_id, new_status_id, remark
  ) VALUES (
    NEW.request_id, NULL, NEW.status_id, 'request created'
  );

  INSERT INTO operation_logs (operation_type, object_type, object_id, content)
  VALUES ('MAINTENANCE_CREATE', 'maintenance_request', CAST(NEW.request_id AS CHAR), 'maintenance request created');
END$$

CREATE TRIGGER trg_maintenance_after_update
AFTER UPDATE ON maintenance_requests
FOR EACH ROW
BEGIN
  IF NOT (OLD.status_id <=> NEW.status_id) THEN
    INSERT INTO maintenance_status_history (
      request_id, old_status_id, new_status_id, remark
    ) VALUES (
      NEW.request_id, OLD.status_id, NEW.status_id, 'status changed'
    );

    INSERT INTO operation_logs (operation_type, object_type, object_id, content)
    VALUES (
      'MAINTENANCE_STATUS_CHANGE',
      'maintenance_request',
      CAST(NEW.request_id AS CHAR),
      CONCAT('maintenance status changed from ', OLD.status_id, ' to ', NEW.status_id)
    );
  END IF;
END$$

DELIMITER ;

-- ---------------------------------------------------------------------
-- Sample data
-- ---------------------------------------------------------------------

INSERT INTO dorm_managers (employee_no, manager_name, phone) VALUES
  ('DM001', 'Dorm Manager One', '13800000001'),
  ('DM002', 'Dorm Manager Two', '13800000002');

INSERT INTO maintenance_staff (staff_no, staff_name, phone, specialty) VALUES
  ('MS001', 'Electrician One', '13900000001', 'electric'),
  ('MS002', 'Plumber One', '13900000002', 'water');

INSERT INTO apartment_buildings (
  building_code, building_name, location, floors, gender_type, total_rooms, remark
) VALUES
  ('A01', 'Apartment A01', 'East Campus', 6, 'male', 2, 'sample male building'),
  ('B01', 'Apartment B01', 'West Campus', 6, 'female', 2, 'sample female building');

INSERT INTO building_manager_assignments (building_id, manager_id) VALUES
  (1, 1),
  (2, 2);

INSERT INTO rooms (building_id, room_no, floor, room_type, capacity) VALUES
  (1, '101', 1, 'four-bed', 4),
  (1, '102', 1, 'four-bed', 4),
  (2, '201', 2, 'four-bed', 4),
  (2, '202', 2, 'four-bed', 4);

INSERT INTO beds (room_id, bed_no) VALUES
  (1, '1'), (1, '2'), (1, '3'), (1, '4'),
  (2, '1'), (2, '2'), (2, '3'), (2, '4'),
  (3, '1'), (3, '2'), (3, '3'), (3, '4'),
  (4, '1'), (4, '2'), (4, '3'), (4, '4');

INSERT INTO students (
  student_no, student_name, gender, phone, college, major, grade, class_name
) VALUES
  ('PB23110001', 'Student One', 'male', '13700000001', 'Computer Science', 'Software Engineering', 2023, 'SE2301'),
  ('PB23110002', 'Student Two', 'male', '13700000002', 'Computer Science', 'Software Engineering', 2023, 'SE2301'),
  ('PB23110003', 'Student Three', 'female', '13700000003', 'Management', 'Information Management', 2023, 'IM2301'),
  ('PB23110004', 'Student Four', 'female', '13700000004', 'Management', 'Information Management', 2023, 'IM2301');

INSERT INTO users (username, password_hash, role, related_id) VALUES
  ('admin', 'plain:admin123', 'system_admin', NULL),
  ('dm001', 'plain:manager123', 'dorm_manager', '1'),
  ('pb23110001', 'plain:student123', 'student', 'PB23110001'),
  ('ms001', 'plain:staff123', 'maintenance_staff', '1');

CALL sp_student_check_in('PB23110001', 1, '2026-05-01', 1);
CALL sp_student_check_in('PB23110002', 2, '2026-05-02', 1);
CALL sp_student_check_in('PB23110003', 9, '2026-05-03', 2);

CALL sp_submit_maintenance_request(
  'PB23110001', 1, 'A01-101', 'electric', 'Desk lamp socket is loose.', @sample_request_id
);
CALL sp_assign_maintenance_request(@sample_request_id, 1, 1);
CALL sp_finish_maintenance_request(@sample_request_id, 'Socket panel was replaced.', 1);

INSERT INTO attachments (
  related_type, related_id, file_name, file_type, file_path, uploaded_by_user_id, remark
) VALUES
  ('maintenance_request', @sample_request_id, 'socket-before.jpg', 'image', '/uploads/maintenance/socket-before.jpg', 3, 'fault photo'),
  ('maintenance_request', @sample_request_id, 'socket-after.jpg', 'image', '/uploads/maintenance/socket-after.jpg', 4, 'repair result photo');

CALL sp_register_visitor_entry(
  'Visitor One', 'male', '13600000001', 'ID-DEMO-001',
  'PB23110001', 1, 'visit classmate', 1, @sample_registration_id
);
CALL sp_register_visitor_leave(@sample_registration_id, DATE_ADD(CURRENT_TIMESTAMP, INTERVAL 2 HOUR));

-- Quick smoke checks.
SELECT * FROM v_building_bed_statistics ORDER BY building_code;
SELECT * FROM v_room_current_students ORDER BY building_code, room_no, bed_no;
SELECT * FROM v_maintenance_request_detail ORDER BY request_id;
