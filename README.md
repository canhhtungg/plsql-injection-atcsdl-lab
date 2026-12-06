# Lab Thực Hành: PL/SQL Injection & Gia Cố An Toàn Trên Oracle Database 21c

Repository phục vụ thực hành và thu thập kết quả/hình ảnh minh chứng cho báo cáo Bài tập lớn môn **An toàn cơ sở dữ liệu - L05** (**Nhóm 03** — Khoa An toàn thông tin, Học viện Kỹ thuật Mật mã).

> [!WARNING]
> **Lưu ý an toàn:** Toàn bộ script chỉ phục vụ mục đích học tập và nghiên cứu trong Pluggable Database cô lập (`LAB_PLSQL`). Không commit tệp `.env` hoặc mật khẩu thật lên GitHub.

---

## 1. Cấu trúc thư mục

```text
plsql-injection-atcsdl-lab/
├── .env.example                 # Mẫu cấu hình biến môi trường kết nối Oracle 21c XE
├── .gitignore                   # Loại trừ .env và các tệp log/tạm
├── README.md                    # Tài liệu hướng dẫn thực hành & chụp ảnh báo cáo
└── lab/
    ├── 00_create_pdb.sql        # Khởi tạo PDB độc lập LAB_PLSQL
    ├── 01_setup_vuln.sql        # Tạo LAB_ADMIN, LAB_USER, 4 bảng và 4 đối tượng PL/SQL lỗi
    ├── 03_patch_secure.sql      # Triển khai 4 bản vá chuẩn Oracle & thu hồi quyền thừa
    ├── 04_verify_controls.sql   # Kiểm chứng bản vá dưới tài khoản LAB_USER
    ├── 05_benchmark_parse.sql   # Đo hiệu năng Hard Parse vs Bind Variable trên V$SQL
    ├── 99_cleanup_pdb.sql       # Dọn dẹp hoàn toàn PDB LAB_PLSQL sau khi xong bài
    └── README.md                # Tóm tắt nhanh trình tự chạy script
```

---

## 2. Chuẩn bị môi trường trên máy thành viên

1. **Cài đặt Oracle Database 21c Express Edition (XE)** và công cụ dòng lệnh `sqlplus` (hoặc Oracle SQL Developer). Đảm bảo hai dịch vụ Windows `OracleServiceXE` và `OracleOraDB21Home1TNSListener` đang ở trạng thái **Running**.
2. **Tạo tệp `.env` từ mẫu:**
   ```powershell
   Copy-Item .env.example .env
   ```
   Mở `.env` và điền mật khẩu cục bộ của bạn cho `PDB_ADMIN_PASS`, `LAB_ADMIN_PASS`, `LAB_USER_PASS`.
3. **Kiểm tra đường dẫn Datafile trong `lab/00_create_pdb.sql`:**
   Mặc định script dùng đường dẫn `C:\APP\A\PRODUCT\21C\ORADATA\XE\...`. Trước khi chạy Bước 1, hãy kiểm tra đường dẫn thư mục `PDBSEED` trên máy của bạn bằng SQL*Plus:
   ```sql
   sqlplus / as sysdba
   SELECT name FROM v$datafile WHERE con_id = 2;
   ```
   Nếu đường dẫn khác (ví dụ `C:\APP\ADMIN\PRODUCT\21C\ORADATA\XE\PDBSEED\`), hãy cập nhật lại cho khớp trong `lab/00_create_pdb.sql`.

---

## 3. Trình tự thực hành & Lấy ảnh minh chứng cho Báo cáo

Tất cả lệnh PowerShell dưới đây giả định bạn đang đứng ở thư mục gốc của repository và đã nạp biến từ `.env`:

```powershell
$envMap = @{}
Get-Content ".env" | ForEach-Object {
    if ($_ -match '^\s*([^#][^=]+)=(.*)$') { $envMap[$matches[1].Trim()] = $matches[2].Trim() }
}
$svc      = "$($envMap['ORACLE_HOST']):$($envMap['ORACLE_PORT'])/$($envMap['ORACLE_SERVICE'])"
$pdbAdmin = "$($envMap['PDB_ADMIN_USER'])/$($envMap['PDB_ADMIN_PASS'])@$svc"
$labUser  = "$($envMap['LAB_USER_NAME'])/$($envMap['LAB_USER_PASS'])@$svc"
```

### Bước 1: Khởi tạo PDB `LAB_PLSQL` và kiểm chứng ranh giới ban đầu (Lấy **Hình 3.1**)
```powershell
sqlplus / as sysdba "@lab/00_create_pdb.sql" $envMap['PDB_ADMIN_USER'] $envMap['PDB_ADMIN_PASS']
sqlplus $pdbAdmin "@lab/01_setup_vuln.sql" $envMap['LAB_ADMIN_PASS'] $envMap['LAB_USER_PASS']
```
Sau đó đăng nhập bằng `LAB_USER` để kiểm tra ranh giới từ chối truy cập trực tiếp bảng mật:
```powershell
sqlplus $labUser
```
```sql
SET SERVEROUTPUT ON
SELECT * FROM lab_admin.secret_records;        -- Kỳ vọng: ORA-00942: table or view does not exist
EXEC lab_admin.search_emp_vuln('SECURITY');    -- Kỳ vọng: Trả về 3 nhân sự phòng An ninh
```
> **Ảnh cần chụp (Hình 3.1):** Màn hình hiển thị trạng thái PDB `LAB_PLSQL` (`OPEN READ WRITE`) và kết quả `LAB_USER` bị từ chối `ORA-00942` khi đọc trực tiếp `LAB_ADMIN.SECRET_RECORDS`.

---

### Bước 2: Kiểm chứng quyền `INHERIT PRIVILEGES` mặc định & chốt chặn `ORA-06598` (Lấy **Hình 3.2**)
Đăng nhập bằng quyền quản trị `pdbAdmin` và chạy truy vấn kiểm tra trên `DBA_TAB_PRIVS`:
```sql
SELECT grantee, owner, table_name, privilege
FROM dba_tab_privs
WHERE privilege = 'INHERIT PRIVILEGES' AND table_name IN ('LAB_ADMIN', 'SYS');
```
Sau đó tạo một hàm `AUTHID CURRENT_USER` trên `LAB_USER`, thực thi `REVOKE INHERIT PRIVILEGES ON USER lab_admin FROM PUBLIC;` rồi gọi thử qua `lab_admin.search_emp_vuln` để ghi nhận thông báo chặn **`ORA-06598: insufficient INHERIT PRIVILEGES privilege`**.
> **Ảnh cần chụp (Hình 3.2):** Bảng `DBA_TAB_PRIVS` hiển thị dòng `PUBLIC -> LAB_ADMIN -> INHERIT PRIVILEGES` và thông báo lỗi `ORA-06598` sau khi chạy `REVOKE`.

---

### Bước 3: Đo lường hiệu năng phân tích cú pháp & Shared Pool (Lấy **Hình 3.3**)
```powershell
sqlplus $pdbAdmin "@lab/05_benchmark_parse.sql"
```
> **Ảnh cần chụp (Hình 3.3):** Kết quả chạy `05_benchmark_parse.sql` hiển thị thời gian thực thi 1.000 vòng lặp giữa ghép chuỗi (`1_DYNAMIC_CONCAT`), Bind Variable (`2_DYNAMIC_BIND`), Static SQL (`3_STATIC_SQL`) và dung lượng chiếm dụng trên `V$SQL`.

---

### Bước 4: Triển khai bản vá và kiểm định đối chứng (Lấy **Hình 4.2**)
```powershell
sqlplus $pdbAdmin "@lab/03_patch_secure.sql"
sqlplus $labUser  "@lab/04_verify_controls.sql"
```
> **Ảnh cần chụp (Hình 4.2):** Nhật ký chạy `04_verify_controls.sql` hiển thị chặn lỗi **`ORA-44003: invalid SQL name`** đối với cột sắp xếp bất hợp lệ và bảng `AUDIT_LOG` lưu nguyên vẹn chuỗi hợp lệ chứa dấu nháy đơn (`'`).

---

### Bước 5: Dọn dẹp môi trường khi hoàn tất (tùy chọn)
```powershell
sqlplus / as sysdba "@lab/99_cleanup_pdb.sql"
```

---

## 4. Danh sách 8 hình cần hoàn thiện để chèn vào Google Docs báo cáo
1. **Ảnh chụp thực nghiệm trực tiếp từ Lab (4 hình):** `Hình 3.1`, `Hình 3.2`, `Hình 3.3`, `Hình 4.2`.
2. **Sơ đồ kiến trúc / luồng tấn công tự vẽ (4 hình, dùng Draw.io / Excalidraw):**
   - `Hình 1.1`: Kiến trúc đồng xử lý giữa PL/SQL Engine, SQL Engine và vùng nhớ Shared Pool (SGA/PGA).
   - `Hình 2.1`: So sánh cây cú pháp AST khi dùng Bind Variable (`:b_dept`) và khi ghép chuỗi (`||`).
   - `Hình 2.2`: Chu trình 2 pha của tấn công tiêm mã bậc hai qua Database Trigger trên Oracle.
   - `Hình 4.1`: Kiến trúc phòng thủ chiều sâu 4 tầng bảo vệ ứng dụng PL/SQL trên Oracle Database.
