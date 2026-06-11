# 学生公寓综合管理系统数据库实现

本工作区已根据需求分析文档完成一套 MySQL 8.0 数据库实现，面向“学生公寓综合管理系统”的数据建模、业务流程、统计查询和数据库高级对象设计。

## 文件说明

- `sql/schema_mysql.sql`：完整重建 `student_dormitory_management` 数据库，包含建表、主外键约束、唯一约束、检查约束、索引、视图、函数、存储过程、触发器和示例数据。
- `sql/report_queries.sql`：需求文档中要求的统计查询和业务查询脚本。
- `app.py`：Flask 后端入口，包含登录、角色权限、基础数据管理、入住/调宿/退宿、维修、访客、附件上传和统计页面。
- `templates/`：前端页面模板。
- `static/style.css`：系统页面样式。
- `uploads/`：应用运行时保存上传文件的目录。
- `requirements.txt`：Python 依赖清单。

## 数据库初始化

```bash
mysql -u root -p < sql/schema_mysql.sql
mysql -u root -p student_dormitory_management < sql/report_queries.sql
```

## 启动应用

### 安装依赖

```bash
pip install -r requirements.txt
```

### 初始化数据库

```bash
mysql -u root -p < sql/schema_mysql.sql
```

### 配置数据库连接

在项目根目录创建 .env 文件，内容示例：

```bash
MYSQL_HOST=127.0.0.1
MYSQL_PORT=3306
MYSQL_USER=root
MYSQL_PASSWORD=数据库密码
MYSQL_DATABASE=student_dormitory_management

```

Flask 项目启动时会自动读取 .env 文件中的环境变量。

### 启动系统

```bash
python app.py
```

访问地址：

```text
http://127.0.0.1:5000
```

### 演示账号

| 角色 | 用户名 | 密码 |
| --- | --- | --- |
| 系统管理员 | `admin` | `admin123` |
| 公寓管理员 | `dm001` | `manager123` |
| 学生 | `pb23110001` | `student123` |
| 维修人员 | `ms001` | `staff123` |

## 需求覆盖

- 角色与登录数据：`users`、`students`、`dorm_managers`、`maintenance_staff`。
- 公寓基础数据：`apartment_buildings`、`rooms`、`beds`、`building_manager_assignments`。
- 入住业务流程：`accommodation_records`、`sp_student_check_in`、`sp_student_check_out`、`sp_transfer_student`、`sp_auto_assign_bed`。
- 维修业务流程：`maintenance_requests`、`maintenance_statuses`、`maintenance_status_history`、`sp_submit_maintenance_request`、`sp_assign_maintenance_request`、`sp_finish_maintenance_request`。
- 访客登记流程：`visitors`、`visitor_registrations`、`sp_register_visitor_entry`、`sp_register_visitor_leave`。
- 附件与可追溯性：`attachments`、`operation_logs`。
- 数据库高级对象：`fn_room_available_beds`、`fn_building_occupancy_rate`，以及自动维护入住状态、释放床位、记录维修状态历史和操作日志的触发器。
- 统计查询功能：公寓楼床位总数、入住床位数、空余床位数、入住率、维修完成率、访客记录、学生历史住宿记录、房间当前入住学生信息。

## 应用功能覆盖

- 登录与权限控制：按系统管理员、公寓管理员、学生、维修人员展示不同菜单，并限制越权访问。
- 基础数据维护：学生、公寓楼、公寓管理员、维修人员、房间、床位的新增、查询、编辑和删除或状态维护。
- 住宿业务：手动入住、自动分配床位、调宿、退宿，并调用数据库存储过程保证事务一致性。
- 维修业务：学生提交维修申报，管理员派单，维修人员开始和完成维修，状态变化写入历史和日志。
- 访客业务：管理员登记访客进入和离开，学生可查看自己的访客记录。
- 附件管理：支持图片、视频和普通文件上传，保存文件路径到 `attachments` 表，图片可在页面预览。
- 统计页面：展示公寓楼入住率、维修完成率、访客记录和房间当前入住学生。
