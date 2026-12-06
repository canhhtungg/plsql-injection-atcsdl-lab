# Hướng dẫn chạy thực nghiệm Lab PL/SQL Injection (Oracle 21c XE)

## 1. Chuẩn bị môi trường
1. Đảm bảo Oracle Database 21c XE đang chạy (`OracleServiceXE` và `OracleOraDB21Home1TNSListener`).
2. Sao chép `.env.example` thành `.env` và điền mật khẩu cục bộ cho môi trường lab (file `.env` đã bị loại trừ khỏi Git).
3. Cài đặt môi trường Python cục bộ (nếu chưa có):
   ```powershell
   uv sync
   ```

## 2. Trình tự chạy các script SQL Lab

| Bước | Script | Quyền thực thi | Mục đích |
| :--- | :--- | :--- | :--- |
| 1 | `lab/00_create_pdb.sql` | `SYSDBA` (`CDB$ROOT`) | Tạo Pluggable Database độc lập `LAB_PLSQL` (chạy 1 lần duy nhất). |
| 2 | `lab/01_setup_vuln.sql` | `LAB_PDBADMIN` trên `LAB_PLSQL` | Khởi tạo `LAB_ADMIN`, `LAB_USER`, 4 bảng mẫu và 4 thủ tục/Trigger lỗi thiết kế Dynamic SQL. |
| 3 | `lab/03_patch_secure.sql` | `LAB_PDBADMIN` trên `LAB_PLSQL` | Triển khai 4 bản vá chuẩn Oracle (Static SQL, Bind Variables, `DBMS_ASSERT`, `AUTHID CURRENT_USER`, `REVOKE INHERIT PRIVILEGES`). |
| 4 | `lab/04_verify_controls.sql` | `LAB_USER` trên `LAB_PLSQL` | Kiểm chứng toàn bộ bản vá trước các đầu vào chứa ký tự đặc biệt và tên cột không hợp lệ. |
| 5 | `lab/05_benchmark_parse.sql` | `LAB_PDBADMIN` trên `LAB_PLSQL` | Đo lường định lượng 1.000 vòng lặp Hard Parse vs Bind Variable vs Static SQL trên `V$SQL`. |
| 6 | `lab/99_cleanup_pdb.sql` | `SYSDBA` (`CDB$ROOT`) | Xóa hoàn toàn PDB `LAB_PLSQL` và datafile khi kết thúc môn học. |

## 3. Lệnh kiểm chứng nhanh (PowerShell)
```powershell
# Chay kiem chung sau khi ap dung ban va (doc bien tu .env)
$envMap = @{}
Get-Content ".env" | ForEach-Object { if ($_ -match '^\s*([^#][^=]+)=(.*)$') { $envMap[$matches[1].Trim()] = $matches[2].Trim() } }
$connUser = "$($envMap['LAB_USER_NAME'])/$($envMap['LAB_USER_PASS'])@$($envMap['ORACLE_HOST']):$($envMap['ORACLE_PORT'])/$($envMap['ORACLE_SERVICE'])"
sqlplus $connUser "@lab/04_verify_controls.sql"
```
