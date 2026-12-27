-- PART 1, Q7: test the role. Connection: homeworku. Press F5.
-- EXPECT ORA-01031 on the last line only (that table was not granted)
SELECT * FROM hr.regions;
INSERT INTO hr.regions VALUES (99, 'Test');
UPDATE hr.regions SET region_name = 'New' WHERE region_id = 99;
DELETE FROM hr.regions WHERE region_id = 99;
ROLLBACK;
CREATE INDEX q7_ix ON hr.regions (region_name);
DROP INDEX q7_ix;
SELECT * FROM hr.countries;
