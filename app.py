import hmac
import os
import uuid
from datetime import date, timedelta
from functools import wraps
from pathlib import Path

import pymysql
from flask import (
    Flask,
    abort,
    flash,
    redirect,
    render_template,
    request,
    send_from_directory,
    session,
    url_for,
)
from pymysql.cursors import DictCursor
from werkzeug.security import check_password_hash
from werkzeug.utils import secure_filename

from dotenv import load_dotenv
load_dotenv()  # 自动读取 .env 文件


BASE_DIR = Path(__file__).resolve().parent
UPLOAD_DIR = BASE_DIR / "uploads"
UPLOAD_DIR.mkdir(exist_ok=True)

app = Flask(__name__)
app.config["SECRET_KEY"] = os.getenv("SECRET_KEY", "dev-secret-change-me")
app.config["UPLOAD_FOLDER"] = str(UPLOAD_DIR)
app.config["MAX_CONTENT_LENGTH"] = 64 * 1024 * 1024

ROLE_LABELS = {
    "system_admin": "系统管理员",
    "dorm_manager": "公寓管理员",
    "student": "学生",
    "maintenance_staff": "维修人员",
}

NAV_ITEMS = {
    "system_admin": [
        ("dashboard", "首页"),
        ("students", "学生"),
        ("buildings", "公寓楼"),
        ("staff", "人员"),
        ("rooms", "房间床位"),
        ("accommodations", "入住管理"),
        ("maintenance", "维修"),
        ("visitors", "访客"),
        ("attachments", "附件"),
        ("reports", "统计"),
    ],
    "dorm_manager": [
        ("dashboard", "首页"),
        ("students", "学生"),
        ("rooms", "房间床位"),
        ("accommodations", "入住管理"),
        ("maintenance", "维修"),
        ("visitors", "访客"),
        ("attachments", "附件"),
        ("reports", "统计"),
    ],
    "student": [
        ("dashboard", "首页"),
        ("my_accommodation", "我的住宿"),
        ("maintenance", "维修申报"),
        ("visitors", "访客记录"),
        ("attachments", "附件"),
    ],
    "maintenance_staff": [
        ("dashboard", "首页"),
        ("maintenance", "维修任务"),
        ("attachments", "附件"),
    ],
}

IMAGE_EXTENSIONS = {".jpg", ".jpeg", ".png", ".gif", ".webp", ".bmp"}
VIDEO_EXTENSIONS = {".mp4", ".mov", ".avi", ".mkv", ".webm"}


def mysql_config():
    return {
        "host": os.getenv("MYSQL_HOST", "127.0.0.1"),
        "port": int(os.getenv("MYSQL_PORT", "3306")),
        "user": os.getenv("MYSQL_USER", "root"),
        "password": os.getenv("MYSQL_PASSWORD", ""),
        "database": os.getenv("MYSQL_DATABASE", "student_dormitory_management"),
        "charset": "utf8mb4",
        "cursorclass": DictCursor,
        "autocommit": False,
    }


def get_conn():
    return pymysql.connect(**mysql_config())


def query_all(sql, params=None):
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute(sql, params or ())
            return cur.fetchall()


def query_one(sql, params=None):
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute(sql, params or ())
            return cur.fetchone()


def execute(sql, params=None):
    with get_conn() as conn:
        try:
            with conn.cursor() as cur:
                cur.execute(sql, params or ())
                new_id = cur.lastrowid
            conn.commit()
            return new_id
        except Exception:
            conn.rollback()
            raise


def execute_many(sql, params_list):
    with get_conn() as conn:
        try:
            with conn.cursor() as cur:
                cur.executemany(sql, params_list)
            conn.commit()
        except Exception:
            conn.rollback()
            raise


def call_and_fetch(call_sql, params, fetch_sql):
    with get_conn() as conn:
        try:
            with conn.cursor() as cur:
                cur.execute(call_sql, params)
                cur.execute(fetch_sql)
                row = cur.fetchone()
            conn.commit()
            return row
        except Exception:
            conn.rollback()
            raise


def current_user():
    if "user_id" not in session:
        return None
    return {
        "user_id": session["user_id"],
        "username": session["username"],
        "role": session["role"],
        "role_label": ROLE_LABELS.get(session["role"], session["role"]),
        "related_id": session.get("related_id"),
    }


@app.context_processor
def inject_common():
    user = current_user()
    return {
        "current_user": user,
        "role_labels": ROLE_LABELS,
        "nav_items": NAV_ITEMS.get(user["role"], []) if user else [],
    }


def login_required(view):
    @wraps(view)
    def wrapped(*args, **kwargs):
        if not current_user():
            return redirect(url_for("login", next=request.full_path))
        return view(*args, **kwargs)

    return wrapped


def roles_required(*roles):
    def decorator(view):
        @wraps(view)
        def wrapped(*args, **kwargs):
            user = current_user()
            if not user:
                return redirect(url_for("login", next=request.full_path))
            if user["role"] not in roles:
                abort(403)
            return view(*args, **kwargs)

        return wrapped

    return decorator


def verify_password(stored_hash, password):
    if not stored_hash:
        return False
    if stored_hash.startswith("plain:"):
        return hmac.compare_digest(stored_hash[6:], password)
    try:
        return check_password_hash(stored_hash, password)
    except ValueError:
        return False


def nullable(value):
    value = (value or "").strip()
    return value or None


def nullable_int(value):
    value = nullable(value)
    return int(value) if value is not None else None


def manager_id_for_operator():
    user = current_user()
    if user and user["role"] == "dorm_manager" and user.get("related_id"):
        return int(user["related_id"])
    return None


def maintenance_status_id(status_code):
    row = query_one(
        "SELECT status_id FROM maintenance_statuses WHERE status_code = %s",
        (status_code,),
    )
    if not row:
        raise RuntimeError(f"维修状态不存在：{status_code}")
    return row["status_id"]


def classify_file(filename):
    ext = Path(filename).suffix.lower()
    if ext in IMAGE_EXTENSIONS:
        return "image"
    if ext in VIDEO_EXTENSIONS:
        return "video"
    if ext:
        return "document"
    return "other"


def decorate_attachments(rows):
    for row in rows:
        file_name = Path(row["file_path"]).name
        row["download_url"] = url_for("uploaded_file", filename=file_name)
        row["is_image"] = row["file_type"] == "image"
    return rows


def option_lists():
    return {
        "students": query_all(
            "SELECT student_no, student_name FROM students ORDER BY student_no"
        ),
        "buildings": query_all(
            "SELECT building_id, building_code, building_name FROM apartment_buildings ORDER BY building_code"
        ),
        "rooms": query_all(
            """
            SELECT r.room_id, ab.building_code, r.room_no
            FROM rooms AS r
            JOIN apartment_buildings AS ab ON ab.building_id = r.building_id
            ORDER BY ab.building_code, r.room_no
            """
        ),
        "idle_beds": query_all(
            """
            SELECT b.bed_id, ab.building_code, r.room_no, b.bed_no
            FROM beds AS b
            JOIN rooms AS r ON r.room_id = b.room_id
            JOIN apartment_buildings AS ab ON ab.building_id = r.building_id
            WHERE b.status = 'idle'
              AND r.status = 'normal'
              AND ab.status = 'normal'
            ORDER BY ab.building_code, r.room_no, b.bed_no
            """
        ),
        "maintenance_staff": query_all(
            "SELECT staff_id, staff_name, specialty FROM maintenance_staff WHERE work_status <> 'inactive' ORDER BY staff_name"
        ),
    }


@app.errorhandler(403)
def forbidden(_error):
    return render_template("error.html", title="无权访问", message="当前角色没有访问该页面的权限。"), 403


@app.errorhandler(404)
def not_found(_error):
    return render_template("error.html", title="页面不存在", message="没有找到请求的页面。"), 404


@app.errorhandler(pymysql.MySQLError)
def mysql_error(error):
    return (
        render_template(
            "error.html",
            title="数据库错误",
            message="数据库连接或 SQL 执行失败，请确认 MySQL 已启动并已导入 sql/schema_mysql.sql。",
            detail=str(error),
        ),
        500,
    )


@app.route("/login", methods=["GET", "POST"])
def login():
    if request.method == "POST":
        username = request.form.get("username", "").strip()
        password = request.form.get("password", "")
        user = query_one(
            """
            SELECT user_id, username, password_hash, role, related_id
            FROM users
            WHERE username = %s
              AND is_active = 1
            """,
            (username,),
        )
        if user and verify_password(user["password_hash"], password):
            session.clear()
            session["user_id"] = user["user_id"]
            session["username"] = user["username"]
            session["role"] = user["role"]
            session["related_id"] = user["related_id"]
            execute(
                "UPDATE users SET last_login_at = CURRENT_TIMESTAMP WHERE user_id = %s",
                (user["user_id"],),
            )
            flash("登录成功。", "success")
            return redirect(request.args.get("next") or url_for("dashboard"))
        flash("用户名或密码不正确。", "error")
    return render_template("login.html")


@app.route("/logout")
def logout():
    session.clear()
    flash("已退出登录。", "success")
    return redirect(url_for("login"))


@app.route("/")
@login_required
def dashboard():
    user = current_user()
    cards = []
    if user["role"] in {"system_admin", "dorm_manager"}:
        cards = [
            ("学生总数", query_one("SELECT COUNT(*) AS c FROM students")["c"]),
            ("已入住学生", query_one("SELECT COUNT(*) AS c FROM accommodation_records WHERE status = 'active'")["c"]),
            ("空闲床位", query_one("SELECT COUNT(*) AS c FROM beds WHERE status = 'idle'")["c"]),
            ("待处理维修", query_one(
                """
                SELECT COUNT(*) AS c
                FROM maintenance_requests AS mr
                JOIN maintenance_statuses AS ms ON ms.status_id = mr.status_id
                WHERE ms.status_code IN ('pending_review', 'accepted', 'in_progress')
                """
            )["c"]),
        ]
    elif user["role"] == "student":
        cards = [
            ("我的住宿记录", query_one("SELECT COUNT(*) AS c FROM accommodation_records WHERE student_no = %s", (user["related_id"],))["c"]),
            ("我的维修申报", query_one("SELECT COUNT(*) AS c FROM maintenance_requests WHERE student_no = %s", (user["related_id"],))["c"]),
            ("我的访客记录", query_one("SELECT COUNT(*) AS c FROM visitor_registrations WHERE student_no = %s", (user["related_id"],))["c"]),
        ]
    else:
        staff_id = int(user["related_id"] or 0)
        cards = [
            ("分配给我的任务", query_one("SELECT COUNT(*) AS c FROM maintenance_requests WHERE assigned_staff_id = %s", (staff_id,))["c"]),
            ("待完成任务", query_one(
                """
                SELECT COUNT(*) AS c
                FROM maintenance_requests AS mr
                JOIN maintenance_statuses AS ms ON ms.status_id = mr.status_id
                WHERE mr.assigned_staff_id = %s
                  AND ms.status_code IN ('accepted', 'in_progress')
                """,
                (staff_id,),
            )["c"]),
        ]
    recent_logs = query_all(
        """
        SELECT operation_type, object_type, object_id, operated_at, content
        FROM operation_logs
        ORDER BY operated_at DESC, log_id DESC
        LIMIT 8
        """
    )
    return render_template("dashboard.html", cards=cards, recent_logs=recent_logs)


@app.route("/students")
@roles_required("system_admin", "dorm_manager")
def students():
    keyword = request.args.get("keyword", "").strip()
    major = request.args.get("major", "").strip()
    class_name = request.args.get("class_name", "").strip()
    sql = "SELECT * FROM students WHERE 1 = 1"
    params = []
    if keyword:
        sql += " AND (student_no LIKE %s OR student_name LIKE %s)"
        params.extend([f"%{keyword}%", f"%{keyword}%"])
    if major:
        sql += " AND major LIKE %s"
        params.append(f"%{major}%")
    if class_name:
        sql += " AND class_name LIKE %s"
        params.append(f"%{class_name}%")
    sql += " ORDER BY student_no"
    return render_template(
        "students.html",
        students=query_all(sql, params),
        filters={"keyword": keyword, "major": major, "class_name": class_name},
    )


@app.post("/students/create")
@roles_required("system_admin")
def student_create():
    execute(
        """
        INSERT INTO students
          (student_no, student_name, gender, phone, college, major, grade, class_name, accommodation_status)
        VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s)
        """,
        (
            request.form["student_no"].strip(),
            request.form["student_name"].strip(),
            request.form["gender"],
            nullable(request.form.get("phone")),
            nullable(request.form.get("college")),
            nullable(request.form.get("major")),
            nullable_int(request.form.get("grade")),
            nullable(request.form.get("class_name")),
            request.form.get("accommodation_status", "not_checked_in"),
        ),
    )
    flash("学生信息已新增。", "success")
    return redirect(url_for("students"))


@app.route("/students/<student_no>/edit", methods=["GET", "POST"])
@roles_required("system_admin")
def student_edit(student_no):
    student = query_one("SELECT * FROM students WHERE student_no = %s", (student_no,))
    if not student:
        abort(404)
    if request.method == "POST":
        execute(
            """
            UPDATE students
            SET student_name = %s,
                gender = %s,
                phone = %s,
                college = %s,
                major = %s,
                grade = %s,
                class_name = %s,
                accommodation_status = %s
            WHERE student_no = %s
            """,
            (
                request.form["student_name"].strip(),
                request.form["gender"],
                nullable(request.form.get("phone")),
                nullable(request.form.get("college")),
                nullable(request.form.get("major")),
                nullable_int(request.form.get("grade")),
                nullable(request.form.get("class_name")),
                request.form.get("accommodation_status", student["accommodation_status"]),
                student_no,
            ),
        )
        flash("学生信息已更新。", "success")
        return redirect(url_for("students"))
    return render_template("student_edit.html", student=student)


@app.post("/students/<student_no>/delete")
@roles_required("system_admin")
def student_delete(student_no):
    execute("DELETE FROM students WHERE student_no = %s", (student_no,))
    flash("学生信息已删除。", "success")
    return redirect(url_for("students"))


@app.route("/buildings")
@roles_required("system_admin")
def buildings():
    rows = query_all("SELECT * FROM apartment_buildings ORDER BY building_code")
    return render_template("buildings.html", buildings=rows)


@app.post("/buildings/create")
@roles_required("system_admin")
def building_create():
    execute(
        """
        INSERT INTO apartment_buildings
          (building_code, building_name, location, floors, gender_type, total_rooms, status, remark)
        VALUES (%s, %s, %s, %s, %s, %s, %s, %s)
        """,
        (
            request.form["building_code"].strip(),
            request.form["building_name"].strip(),
            nullable(request.form.get("location")),
            int(request.form["floors"]),
            request.form["gender_type"],
            nullable_int(request.form.get("total_rooms")) or 0,
            request.form.get("status", "normal"),
            nullable(request.form.get("remark")),
        ),
    )
    flash("公寓楼已新增。", "success")
    return redirect(url_for("buildings"))


@app.route("/buildings/<int:building_id>/edit", methods=["GET", "POST"])
@roles_required("system_admin")
def building_edit(building_id):
    building = query_one(
        "SELECT * FROM apartment_buildings WHERE building_id = %s",
        (building_id,),
    )
    if not building:
        abort(404)
    if request.method == "POST":
        execute(
            """
            UPDATE apartment_buildings
            SET building_code = %s,
                building_name = %s,
                location = %s,
                floors = %s,
                gender_type = %s,
                total_rooms = %s,
                status = %s,
                remark = %s
            WHERE building_id = %s
            """,
            (
                request.form["building_code"].strip(),
                request.form["building_name"].strip(),
                nullable(request.form.get("location")),
                int(request.form["floors"]),
                request.form["gender_type"],
                nullable_int(request.form.get("total_rooms")) or 0,
                request.form.get("status", "normal"),
                nullable(request.form.get("remark")),
                building_id,
            ),
        )
        flash("公寓楼信息已更新。", "success")
        return redirect(url_for("buildings"))
    return render_template("building_edit.html", building=building)


@app.post("/buildings/<int:building_id>/delete")
@roles_required("system_admin")
def building_delete(building_id):
    execute("DELETE FROM apartment_buildings WHERE building_id = %s", (building_id,))
    flash("公寓楼已删除。", "success")
    return redirect(url_for("buildings"))


@app.route("/staff")
@roles_required("system_admin")
def staff():
    managers = query_all("SELECT * FROM dorm_managers ORDER BY employee_no")
    workers = query_all("SELECT * FROM maintenance_staff ORDER BY staff_no")
    return render_template("staff.html", managers=managers, workers=workers)


@app.post("/staff/managers/create")
@roles_required("system_admin")
def manager_create():
    execute(
        """
        INSERT INTO dorm_managers (employee_no, manager_name, phone, work_status)
        VALUES (%s, %s, %s, %s)
        """,
        (
            request.form["employee_no"].strip(),
            request.form["manager_name"].strip(),
            nullable(request.form.get("phone")),
            request.form.get("work_status", "active"),
        ),
    )
    flash("公寓管理员已新增。", "success")
    return redirect(url_for("staff"))


@app.post("/staff/managers/<int:manager_id>/update")
@roles_required("system_admin")
def manager_update(manager_id):
    execute(
        """
        UPDATE dorm_managers
        SET employee_no = %s,
            manager_name = %s,
            phone = %s,
            work_status = %s
        WHERE manager_id = %s
        """,
        (
            request.form["employee_no"].strip(),
            request.form["manager_name"].strip(),
            nullable(request.form.get("phone")),
            request.form.get("work_status", "active"),
            manager_id,
        ),
    )
    flash("公寓管理员信息已更新。", "success")
    return redirect(url_for("staff"))


@app.post("/staff/managers/<int:manager_id>/delete")
@roles_required("system_admin")
def manager_delete(manager_id):
    execute("DELETE FROM dorm_managers WHERE manager_id = %s", (manager_id,))
    flash("公寓管理员已删除。", "success")
    return redirect(url_for("staff"))


@app.post("/staff/workers/create")
@roles_required("system_admin")
def worker_create():
    execute(
        """
        INSERT INTO maintenance_staff (staff_no, staff_name, phone, specialty, work_status)
        VALUES (%s, %s, %s, %s, %s)
        """,
        (
            request.form["staff_no"].strip(),
            request.form["staff_name"].strip(),
            nullable(request.form.get("phone")),
            nullable(request.form.get("specialty")),
            request.form.get("work_status", "available"),
        ),
    )
    flash("维修人员已新增。", "success")
    return redirect(url_for("staff"))


@app.post("/staff/workers/<int:staff_id>/update")
@roles_required("system_admin")
def worker_update(staff_id):
    execute(
        """
        UPDATE maintenance_staff
        SET staff_no = %s,
            staff_name = %s,
            phone = %s,
            specialty = %s,
            work_status = %s
        WHERE staff_id = %s
        """,
        (
            request.form["staff_no"].strip(),
            request.form["staff_name"].strip(),
            nullable(request.form.get("phone")),
            nullable(request.form.get("specialty")),
            request.form.get("work_status", "available"),
            staff_id,
        ),
    )
    flash("维修人员信息已更新。", "success")
    return redirect(url_for("staff"))


@app.post("/staff/workers/<int:staff_id>/delete")
@roles_required("system_admin")
def worker_delete(staff_id):
    execute("DELETE FROM maintenance_staff WHERE staff_id = %s", (staff_id,))
    flash("维修人员已删除。", "success")
    return redirect(url_for("staff"))


@app.route("/rooms")
@roles_required("system_admin", "dorm_manager")
def rooms():
    building_id = request.args.get("building_id")
    params = []
    where = ""
    if building_id:
        where = "WHERE r.building_id = %s"
        params.append(int(building_id))
    rows = query_all(
        f"""
        SELECT r.*, ab.building_code, ab.building_name,
               fn_room_available_beds(r.room_id) AS idle_beds
        FROM rooms AS r
        JOIN apartment_buildings AS ab ON ab.building_id = r.building_id
        {where}
        ORDER BY ab.building_code, r.floor, r.room_no
        """,
        params,
    )
    buildings_list = query_all(
        "SELECT building_id, building_code, building_name FROM apartment_buildings ORDER BY building_code"
    )
    return render_template("rooms.html", rooms=rows, buildings=buildings_list, selected_building=building_id)


@app.post("/rooms/create")
@roles_required("system_admin", "dorm_manager")
def room_create():
    room_id = execute(
        """
        INSERT INTO rooms (building_id, room_no, floor, room_type, capacity, status, remark)
        VALUES (%s, %s, %s, %s, %s, %s, %s)
        """,
        (
            int(request.form["building_id"]),
            request.form["room_no"].strip(),
            int(request.form["floor"]),
            nullable(request.form.get("room_type")),
            int(request.form["capacity"]),
            request.form.get("status", "normal"),
            nullable(request.form.get("remark")),
        ),
    )
    bed_count = nullable_int(request.form.get("bed_count")) or 0
    if bed_count > 0:
        execute_many(
            "INSERT INTO beds (room_id, bed_no) VALUES (%s, %s)",
            [(room_id, str(i)) for i in range(1, bed_count + 1)],
        )
    flash("房间已新增。", "success")
    return redirect(url_for("rooms", building_id=request.form["building_id"]))


@app.post("/rooms/<int:room_id>/update")
@roles_required("system_admin", "dorm_manager")
def room_update(room_id):
    execute(
        """
        UPDATE rooms
        SET room_no = %s,
            floor = %s,
            room_type = %s,
            capacity = %s,
            status = %s,
            remark = %s
        WHERE room_id = %s
        """,
        (
            request.form["room_no"].strip(),
            int(request.form["floor"]),
            nullable(request.form.get("room_type")),
            int(request.form["capacity"]),
            request.form["status"],
            nullable(request.form.get("remark")),
            room_id,
        ),
    )
    flash("房间信息已更新。", "success")
    return redirect(url_for("rooms", building_id=request.form.get("building_id")))


@app.route("/rooms/<int:room_id>/beds")
@roles_required("system_admin", "dorm_manager")
def room_beds(room_id):
    room = query_one(
        """
        SELECT r.*, ab.building_code, ab.building_name
        FROM rooms AS r
        JOIN apartment_buildings AS ab ON ab.building_id = r.building_id
        WHERE r.room_id = %s
        """,
        (room_id,),
    )
    if not room:
        abort(404)
    beds = query_all("SELECT * FROM beds WHERE room_id = %s ORDER BY bed_no", (room_id,))
    students_in_room = query_all(
        "SELECT * FROM v_room_current_students WHERE room_id = %s ORDER BY bed_no",
        (room_id,),
    )
    return render_template("room_beds.html", room=room, beds=beds, students=students_in_room)


@app.post("/rooms/<int:room_id>/beds/create")
@roles_required("system_admin", "dorm_manager")
def bed_create(room_id):
    execute(
        "INSERT INTO beds (room_id, bed_no, status, remark) VALUES (%s, %s, %s, %s)",
        (
            room_id,
            request.form["bed_no"].strip(),
            request.form.get("status", "idle"),
            nullable(request.form.get("remark")),
        ),
    )
    flash("床位已新增。", "success")
    return redirect(url_for("room_beds", room_id=room_id))


@app.post("/beds/<int:bed_id>/status")
@roles_required("system_admin", "dorm_manager")
def bed_status(bed_id):
    room_id = int(request.form["room_id"])
    execute(
        "UPDATE beds SET status = %s, remark = %s WHERE bed_id = %s",
        (request.form["status"], nullable(request.form.get("remark")), bed_id),
    )
    flash("床位状态已更新。", "success")
    return redirect(url_for("room_beds", room_id=room_id))


@app.route("/accommodations")
@roles_required("system_admin", "dorm_manager")
def accommodations():
    active_rows = query_all(
        """
        SELECT *
        FROM v_room_current_students
        ORDER BY building_code, room_no, bed_no
        """
    )
    history = query_all(
        """
        SELECT *
        FROM v_student_accommodation_history
        ORDER BY check_in_date DESC, record_id DESC
        LIMIT 80
        """
    )
    return render_template(
        "accommodations.html",
        active_rows=active_rows,
        history=history,
        options=option_lists(),
    )


@app.post("/accommodations/check-in")
@roles_required("system_admin", "dorm_manager")
def accommodation_check_in():
    execute(
        "CALL sp_student_check_in(%s, %s, %s, %s)",
        (
            request.form["student_no"],
            int(request.form["bed_id"]),
            nullable(request.form.get("check_in_date")),
            manager_id_for_operator(),
        ),
    )
    flash("入住办理成功。", "success")
    return redirect(url_for("accommodations"))


@app.post("/accommodations/auto-assign")
@roles_required("system_admin", "dorm_manager")
def accommodation_auto_assign():
    row = call_and_fetch(
        "CALL sp_auto_assign_bed(%s, %s, @assigned_bed_id, @record_id)",
        (request.form["student_no"], manager_id_for_operator()),
        "SELECT @assigned_bed_id AS bed_id, @record_id AS record_id",
    )
    flash(f"自动分配成功，床位编号：{row['bed_id']}。", "success")
    return redirect(url_for("accommodations"))


@app.post("/accommodations/check-out")
@roles_required("system_admin", "dorm_manager")
def accommodation_check_out():
    execute(
        "CALL sp_student_check_out(%s, %s, %s)",
        (
            request.form["student_no"],
            nullable(request.form.get("check_out_date")),
            manager_id_for_operator(),
        ),
    )
    flash("退宿办理成功。", "success")
    return redirect(url_for("accommodations"))


@app.post("/accommodations/transfer")
@roles_required("system_admin", "dorm_manager")
def accommodation_transfer():
    execute(
        "CALL sp_transfer_student(%s, %s, %s, %s)",
        (
            request.form["student_no"],
            int(request.form["new_bed_id"]),
            nullable(request.form.get("transfer_date")),
            manager_id_for_operator(),
        ),
    )
    flash("调宿办理成功。", "success")
    return redirect(url_for("accommodations"))


@app.route("/my/accommodation")
@login_required
def my_accommodation():
    user = current_user()
    if user["role"] != "student":
        return redirect(url_for("accommodations"))
    history = query_all(
        """
        SELECT *
        FROM v_student_accommodation_history
        WHERE student_no = %s
        ORDER BY check_in_date DESC, record_id DESC
        """,
        (user["related_id"],),
    )
    return render_template("my_accommodation.html", history=history)


def maintenance_rows():
    user = current_user()
    where = []
    params = []
    if user["role"] == "student":
        where.append("mr.student_no = %s")
        params.append(user["related_id"])
    elif user["role"] == "maintenance_staff":
        where.append("mr.assigned_staff_id = %s")
        params.append(int(user["related_id"] or 0))
    status_code = request.args.get("status_code", "").strip()
    if status_code:
        where.append("ms.status_code = %s")
        params.append(status_code)
    clause = "WHERE " + " AND ".join(where) if where else ""
    return query_all(
        f"""
        SELECT mr.request_id, mr.student_no, s.student_name, mr.room_id,
               mr.location, mr.maintenance_type, mr.description, mr.submitted_at,
               mr.handled_at, mr.result, ms.status_code, ms.status_name,
               st.staff_name AS assigned_staff_name, st.staff_id AS assigned_staff_id
        FROM maintenance_requests AS mr
        JOIN students AS s ON s.student_no = mr.student_no
        JOIN maintenance_statuses AS ms ON ms.status_id = mr.status_id
        LEFT JOIN maintenance_staff AS st ON st.staff_id = mr.assigned_staff_id
        {clause}
        ORDER BY mr.submitted_at DESC, mr.request_id DESC
        """,
        params,
    )


@app.route("/maintenance")
@login_required
def maintenance():
    rows = maintenance_rows()
    statuses = query_all("SELECT * FROM maintenance_statuses ORDER BY sort_order")
    opts = option_lists()
    return render_template(
        "maintenance.html",
        requests=rows,
        statuses=statuses,
        options=opts,
        selected_status=request.args.get("status_code", ""),
    )


@app.post("/maintenance/create")
@login_required
def maintenance_create():
    user = current_user()
    if user["role"] == "maintenance_staff":
        abort(403)
    student_no = user["related_id"] if user["role"] == "student" else request.form["student_no"]
    row = call_and_fetch(
        "CALL sp_submit_maintenance_request(%s, %s, %s, %s, %s, @request_id)",
        (
            student_no,
            nullable_int(request.form.get("room_id")),
            request.form["location"].strip(),
            request.form["maintenance_type"].strip(),
            request.form["description"].strip(),
        ),
        "SELECT @request_id AS request_id",
    )
    flash(f"维修申报已提交，编号：{row['request_id']}。", "success")
    return redirect(url_for("maintenance"))


@app.post("/maintenance/<int:request_id>/assign")
@roles_required("system_admin", "dorm_manager")
def maintenance_assign(request_id):
    execute(
        "CALL sp_assign_maintenance_request(%s, %s, %s)",
        (request_id, int(request.form["staff_id"]), manager_id_for_operator()),
    )
    flash("维修任务已分配。", "success")
    return redirect(url_for("maintenance"))


@app.post("/maintenance/<int:request_id>/start")
@roles_required("system_admin", "dorm_manager", "maintenance_staff")
def maintenance_start(request_id):
    user = current_user()
    if user["role"] == "maintenance_staff":
        assigned = query_one(
            "SELECT assigned_staff_id FROM maintenance_requests WHERE request_id = %s",
            (request_id,),
        )
        if not assigned or assigned["assigned_staff_id"] != int(user["related_id"] or 0):
            abort(403)
    execute(
        "UPDATE maintenance_requests SET status_id = %s WHERE request_id = %s",
        (maintenance_status_id("in_progress"), request_id),
    )
    flash("维修状态已更新为维修中。", "success")
    return redirect(url_for("maintenance"))


@app.post("/maintenance/<int:request_id>/finish")
@roles_required("system_admin", "dorm_manager", "maintenance_staff")
def maintenance_finish(request_id):
    user = current_user()
    staff_id = nullable_int(user["related_id"]) if user["role"] == "maintenance_staff" else nullable_int(request.form.get("staff_id"))
    execute(
        "CALL sp_finish_maintenance_request(%s, %s, %s)",
        (request_id, request.form["result"].strip(), staff_id),
    )
    flash("维修任务已完成。", "success")
    return redirect(url_for("maintenance"))


@app.post("/maintenance/<int:request_id>/cancel")
@roles_required("system_admin", "dorm_manager")
def maintenance_cancel(request_id):
    execute(
        "UPDATE maintenance_requests SET status_id = %s WHERE request_id = %s",
        (maintenance_status_id("cancelled"), request_id),
    )
    flash("维修申报已取消。", "success")
    return redirect(url_for("maintenance"))


@app.route("/visitors")
@login_required
def visitors():
    user = current_user()
    if user["role"] == "maintenance_staff":
        abort(403)
    params = []
    where = ""
    if user["role"] == "student":
        where = "WHERE student_no = %s"
        params.append(user["related_id"])
    rows = query_all(
        f"""
        SELECT *
        FROM v_visitor_registration_detail
        {where}
        ORDER BY entry_time DESC, registration_id DESC
        LIMIT 120
        """,
        params,
    )
    return render_template("visitors.html", visitors=rows, options=option_lists())


@app.post("/visitors/entry")
@roles_required("system_admin", "dorm_manager")
def visitor_entry():
    row = call_and_fetch(
        "CALL sp_register_visitor_entry(%s, %s, %s, %s, %s, %s, %s, %s, @registration_id)",
        (
            request.form["visitor_name"].strip(),
            request.form.get("gender", "unknown"),
            nullable(request.form.get("phone")),
            nullable(request.form.get("id_number")),
            request.form["student_no"],
            int(request.form["building_id"]),
            request.form["visit_reason"].strip(),
            manager_id_for_operator(),
        ),
        "SELECT @registration_id AS registration_id",
    )
    flash(f"访客进入已登记，登记编号：{row['registration_id']}。", "success")
    return redirect(url_for("visitors"))


@app.post("/visitors/<int:registration_id>/leave")
@roles_required("system_admin", "dorm_manager")
def visitor_leave(registration_id):
    execute("CALL sp_register_visitor_leave(%s, %s)", (registration_id, None))
    flash("访客离开时间已登记。", "success")
    return redirect(url_for("visitors"))


@app.route("/attachments")
@login_required
def attachments():
    related_type = request.args.get("related_type", "").strip()
    related_id = request.args.get("related_id", "").strip()
    where = []
    params = []
    if related_type:
        where.append("related_type = %s")
        params.append(related_type)
    if related_id:
        where.append("related_id = %s")
        params.append(int(related_id))
    clause = "WHERE " + " AND ".join(where) if where else ""
    rows = query_all(
        f"""
        SELECT *
        FROM attachments
        {clause}
        ORDER BY uploaded_at DESC, attachment_id DESC
        LIMIT 120
        """,
        params,
    )
    return render_template(
        "attachments.html",
        attachments=decorate_attachments(rows),
        related_type=related_type,
        related_id=related_id,
    )


@app.route("/attachments/upload", methods=["GET", "POST"])
@login_required
def attachment_upload():
    if request.method == "POST":
        file = request.files.get("file")
        if not file or not file.filename:
            flash("请选择要上传的文件。", "error")
            return redirect(request.url)
        original_name = secure_filename(file.filename)
        stored_name = f"{uuid.uuid4().hex}_{original_name}"
        file.save(UPLOAD_DIR / stored_name)
        related_type = request.form["related_type"]
        related_id = int(request.form["related_id"])
        file_type = request.form.get("file_type") or classify_file(original_name)
        execute(
            """
            INSERT INTO attachments
              (related_type, related_id, file_name, file_type, file_path, uploaded_by_user_id, remark)
            VALUES (%s, %s, %s, %s, %s, %s, %s)
            """,
            (
                related_type,
                related_id,
                file.filename,
                file_type,
                f"uploads/{stored_name}",
                session["user_id"],
                nullable(request.form.get("remark")),
            ),
        )
        flash("附件已上传。", "success")
        return redirect(url_for("attachments", related_type=related_type, related_id=related_id))
    return render_template(
        "attachment_upload.html",
        related_type=request.args.get("related_type", "maintenance_request"),
        related_id=request.args.get("related_id", ""),
    )


@app.route("/uploads/<path:filename>")
@login_required
def uploaded_file(filename):
    return send_from_directory(app.config["UPLOAD_FOLDER"], filename)


@app.route("/reports")
@roles_required("system_admin", "dorm_manager")
def reports():
    start_date = request.args.get("start_date") or str(date.today() - timedelta(days=30))
    end_date = request.args.get("end_date") or str(date.today())
    building_stats = query_all("SELECT * FROM v_building_bed_statistics ORDER BY building_code")
    maintenance_summary = query_one(
        """
        SELECT COUNT(*) AS request_count,
               SUM(CASE WHEN ms.status_code = 'completed' THEN 1 ELSE 0 END) AS completed_count,
               ROUND(
                 SUM(CASE WHEN ms.status_code = 'completed' THEN 1 ELSE 0 END) / NULLIF(COUNT(*), 0) * 100,
                 2
               ) AS completion_rate
        FROM maintenance_requests AS mr
        JOIN maintenance_statuses AS ms ON ms.status_id = mr.status_id
        WHERE mr.submitted_at >= %s
          AND mr.submitted_at < DATE_ADD(%s, INTERVAL 1 DAY)
        """,
        (start_date, end_date),
    )
    visitor_rows = query_all(
        """
        SELECT *
        FROM v_visitor_registration_detail
        WHERE entry_time >= %s
          AND entry_time < DATE_ADD(%s, INTERVAL 1 DAY)
        ORDER BY entry_time DESC
        LIMIT 50
        """,
        (start_date, end_date),
    )
    room_students = query_all(
        """
        SELECT *
        FROM v_room_current_students
        ORDER BY building_code, room_no, bed_no
        LIMIT 80
        """
    )
    return render_template(
        "reports.html",
        start_date=start_date,
        end_date=end_date,
        building_stats=building_stats,
        maintenance_summary=maintenance_summary,
        visitors=visitor_rows,
        room_students=room_students,
    )


if __name__ == "__main__":
    app.run(host="127.0.0.1", port=int(os.getenv("PORT", "5000")), debug=True)
