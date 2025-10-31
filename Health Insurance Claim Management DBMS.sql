-- ----------------------------
-- Health Insurance Claim Management
-- Run this whole file in MySQL Workbench (new query tab) after connecting.
-- ----------------------------

-- 1. Create schema
DROP DATABASE IF EXISTS health_claims;
CREATE DATABASE health_claims;
USE health_claims;

-- 2. Tables

-- Patients
CREATE TABLE patient (
  patient_id INT AUTO_INCREMENT PRIMARY KEY,
  first_name VARCHAR(50) NOT NULL,
  last_name VARCHAR(50) NOT NULL,
  dob DATE,
  gender ENUM('M','F','Other'),
  phone VARCHAR(20),
  email VARCHAR(100),
  address TEXT,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- Insurance policies
CREATE TABLE policy (
  policy_id INT AUTO_INCREMENT PRIMARY KEY,
  policy_number VARCHAR(50) NOT NULL UNIQUE,
  patient_id INT NOT NULL,
  insurer VARCHAR(100) NOT NULL,
  start_date DATE,
  end_date DATE,
  coverage_amount DECIMAL(12,2) DEFAULT 0,
  premium DECIMAL(10,2) DEFAULT 0,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (patient_id) REFERENCES patient(patient_id) ON DELETE CASCADE
);

-- Healthcare providers (hospitals / clinics)
CREATE TABLE provider (
  provider_id INT AUTO_INCREMENT PRIMARY KEY,
  name VARCHAR(150) NOT NULL,
  contact_person VARCHAR(100),
  phone VARCHAR(30),
  email VARCHAR(100),
  address TEXT,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- Claim statuses (lookup)
CREATE TABLE claim_status (
  status_id INT PRIMARY KEY,
  status_name VARCHAR(30) NOT NULL
);

INSERT INTO claim_status (status_id, status_name) VALUES
(1,'Submitted'), (2,'Under Review'), (3,'Approved'), (4,'Rejected'), (5,'Paid'), (6,'Closed');

-- Claims
CREATE TABLE claim (
  claim_id INT AUTO_INCREMENT PRIMARY KEY,
  claim_number VARCHAR(60) NOT NULL UNIQUE,
  patient_id INT NOT NULL,
  policy_id INT NOT NULL,
  provider_id INT NOT NULL,
  claim_date DATE NOT NULL,
  service_date DATE,
  total_amount DECIMAL(12,2) NOT NULL,
  diagnosis VARCHAR(255),
  notes TEXT,
  status_id INT NOT NULL DEFAULT 1,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  FOREIGN KEY (patient_id) REFERENCES patient(patient_id),
  FOREIGN KEY (policy_id) REFERENCES policy(policy_id),
  FOREIGN KEY (provider_id) REFERENCES provider(provider_id),
  FOREIGN KEY (status_id) REFERENCES claim_status(status_id)
);

-- Payments for claims
CREATE TABLE payment (
  payment_id INT AUTO_INCREMENT PRIMARY KEY,
  claim_id INT NOT NULL,
  payment_date DATE NOT NULL,
  amount DECIMAL(12,2) NOT NULL,
  payment_method VARCHAR(50),
  reference VARCHAR(100),
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (claim_id) REFERENCES claim(claim_id) ON DELETE CASCADE
);

-- Audit/log table for claim actions
CREATE TABLE claim_audit (
  audit_id INT AUTO_INCREMENT PRIMARY KEY,
  claim_id INT NOT NULL,
  action VARCHAR(100) NOT NULL,
  performed_by VARCHAR(100),
  action_date TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  remarks TEXT,
  FOREIGN KEY (claim_id) REFERENCES claim(claim_id) ON DELETE CASCADE
);

-- 3. Sample data
INSERT INTO patient (first_name, last_name, dob, gender, phone, email, address)
VALUES
('Ravi','Kumar','1985-07-12','M','+91-9876543210','ravi@example.com','Chennai'),
('Meena','Sharma','1990-03-20','F','+91-9123456780','meena@example.com','Bengaluru');

INSERT INTO provider (name, contact_person, phone, email, address)
VALUES
('City Hospital','Dr. Anand','+91-44-1234567','contact@cityhospital.com','Chennai'),
('Green Clinic','Dr. Priya','+91-80-7654321','info@greenclinic.com','Bengaluru');

INSERT INTO policy (policy_number, patient_id, insurer, start_date, end_date, coverage_amount, premium)
VALUES
('POL10001', 1, 'ABC Insurance Ltd', '2024-01-01','2026-12-31', 500000.00, 12000.00),
('POL10002', 2, 'XYZ HealthCare', '2025-01-01','2025-12-31', 200000.00, 8000.00);

INSERT INTO claim (claim_number, patient_id, policy_id, provider_id, claim_date, service_date, total_amount, diagnosis, notes, status_id)
VALUES
('CLM-2025-0001', 1, 1, 1, '2025-08-05','2025-08-03', 45000.00, 'Appendicitis','Emergency surgery', 1),
('CLM-2025-0002', 2, 2, 2, '2025-09-12','2025-09-10', 15000.00, 'Fracture','OPD fracture management', 2);

-- 4. Useful indexes
CREATE INDEX idx_claim_patient ON claim(patient_id);
CREATE INDEX idx_claim_status ON claim(status_id);
CREATE INDEX idx_policy_patient ON policy(patient_id);

-- 5. Views (dashboard-friendly)
CREATE OR REPLACE VIEW vw_claim_summary AS
SELECT c.claim_id, c.claim_number, CONCAT(p.first_name,' ', p.last_name) AS patient_name,
pol.policy_number, prov.name AS provider_name, c.claim_date, c.service_date,
c.total_amount, cs.status_name
FROM claim c
JOIN patient p ON c.patient_id = p.patient_id
JOIN policy pol ON c.policy_id = pol.policy_id
JOIN provider prov ON c.provider_id = prov.provider_id
JOIN claim_status cs ON c.status_id = cs.status_id;

-- 6. Stored procedures & functions

-- submit a claim
DELIMITER //
CREATE PROCEDURE submit_claim(
  IN p_claim_number VARCHAR(60),
  IN p_patient_id INT,
  IN p_policy_id INT,
  IN p_provider_id INT,
  IN p_claim_date DATE,
  IN p_service_date DATE,
  IN p_total_amount DECIMAL(12,2),
  IN p_diagnosis VARCHAR(255),
  IN p_notes TEXT
)
BEGIN
  INSERT INTO claim (claim_number, patient_id, policy_id, provider_id, claim_date, service_date, total_amount, diagnosis, notes, status_id)
  VALUES (p_claim_number, p_patient_id, p_policy_id, p_provider_id, p_claim_date, p_service_date, p_total_amount, p_diagnosis, p_notes, 1);
  INSERT INTO claim_audit (claim_id, action, performed_by, remarks)
  VALUES (LAST_INSERT_ID(), 'Submitted', 'System', CONCAT('Claim submitted with amount: ', p_total_amount));
END //
DELIMITER ;

-- update claim status (approve/reject/under review/etc.)
DELIMITER //
CREATE PROCEDURE update_claim_status(
  IN p_claim_id INT,
  IN p_new_status_id INT,
  IN p_performed_by VARCHAR(100),
  IN p_remarks TEXT
)
BEGIN
  UPDATE claim SET status_id = p_new_status_id WHERE claim_id = p_claim_id;
  INSERT INTO claim_audit (claim_id, action, performed_by, remarks)
    VALUES (p_claim_id, CONCAT('Status changed to ', (SELECT status_name FROM claim_status WHERE status_id = p_new_status_id)),
            p_performed_by, p_remarks);
END //
DELIMITER ;

-- process payment
DELIMITER //
CREATE PROCEDURE process_payment(
  IN p_claim_id INT,
  IN p_payment_date DATE,
  IN p_amount DECIMAL(12,2),
  IN p_method VARCHAR(50),
  IN p_reference VARCHAR(100)
)
BEGIN
  INSERT INTO payment (claim_id, payment_date, amount, payment_method, reference)
    VALUES (p_claim_id, p_payment_date, p_amount, p_method, p_reference);
  -- mark claim as Paid (status_id = 5) if total payments >= claim amount
  DECLARE total_paid DECIMAL(12,2);
  SELECT COALESCE(SUM(amount),0) INTO total_paid FROM payment WHERE claim_id = p_claim_id;
  IF total_paid >= (SELECT total_amount FROM claim WHERE claim_id = p_claim_id) THEN
    UPDATE claim SET status_id = 5 WHERE claim_id = p_claim_id;
    INSERT INTO claim_audit (claim_id, action, performed_by, remarks)
      VALUES (p_claim_id, 'Marked as Paid', 'Billing', CONCAT('Total paid: ', total_paid));
  ELSE
    INSERT INTO claim_audit (claim_id, action, performed_by, remarks)
      VALUES (p_claim_id, 'Partial Payment', 'Billing', CONCAT('Paid: ', p_amount, ' | Total so far: ', total_paid));
  END IF;
END //
DELIMITER ;

-- 7. Sample queries to test
-- a) show claim summary
SELECT * FROM vw_claim_summary;

-- b) view audit log
SELECT * FROM claim_audit ORDER BY action_date DESC;

-- c) claim payments
SELECT p.payment_id, c.claim_number, p.payment_date, p.amount, p.payment_method, p.reference
FROM payment p JOIN claim c ON p.claim_id = c.claim_id;

-- d) get claims by status example
SELECT * FROM vw_claim_summary WHERE status_name = 'Submitted';

-- ----------------------------
-- End of script
-- ----------------------------
SELECT * FROM patient;
SELECT * FROM policy;
SELECT * FROM provider;
SELECT * FROM claim;
SELECT * FROM vw_claim_summary;
CALL submit_claim('CLM-2025-0003', 1, 1, 1, '2025-10-31', '2025-10-30', 20000.00, 'Migraine Treatment', 'OPD visit');
SELECT * FROM claim;
CALL update_claim_status(3, 2, 'Verifier1', 'Moved to review phase');
SELECT claim_number, status_id FROM claim;
CALL process_payment(1, '2025-11-05', 45000.00, 'NEFT', 'TXN12345');
SELECT * FROM claim_audit ORDER BY action_date DESC;






