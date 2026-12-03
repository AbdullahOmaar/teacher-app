# Import format (demo export)
Four CSV files (UTF-8, header row) or one JSON with the same four arrays. Fake/demo data only.

- students: id,name,group_id,phone
- groups: id,name,capacity,day,time   (day 0=Sunday..6=Saturday; time free text, e.g. "5:00 م")
- invoices: student_id,month,amount,paid,due   (due = YYYY-MM-DD)
- attendance: student_id,date,status   (status = present|absent|late)
- grades (optional): student_id,title,score,max,date
- homework (optional): id,group_id,title,due
- submissions (optional): homework_id,student_id,status   (status = submitted|missing)

Bad rows (missing field, unknown group/student, bad date/number/status) make the import fail loudly instead of guessing.
Run the bot on it: `MISTER_CSV_DIR=path npm run mister` or `MISTER_JSON=file.json npm run mister`.
