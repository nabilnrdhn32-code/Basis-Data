-- =====================================================================
-- Partisi Tabel - Database manajemen_parkir (MariaDB 10.11)
-- Jalankan di XAMPP Shell (mysql -u root), per bagian.
-- Syarat: lima tabel asli sudah ada.
--
-- Backup awal (di shell Windows, BUKAN di prompt MariaDB):
--   mysqldump -u root manajemen_parkir > db_sebelum_partisi.sql
-- =====================================================================

USE manajemen_parkir;

-- 1. PERSIAPAN -------------------------------------------------------
SELECT PLUGIN_NAME, PLUGIN_STATUS
FROM INFORMATION_SCHEMA.PLUGINS
WHERE PLUGIN_NAME = 'partition';

-- PERHATIAN: menghapus tabel demo lama beserta isinya
DROP TABLE IF EXISTS transaksi_range, pembayaran_list, log_gerbang,
  log_gerbang_key, log_gerbang_linear, transaksi_sub, tes_null, arsip_nov;

SHOW TABLES;

-- 1.3 Sengaja gagal (ERROR 1217). Hapus tanda komentar untuk mencoba.
-- ALTER TABLE tabel_transaksi PARTITION BY RANGE COLUMNS(waktu_masuk) (
--   PARTITION p0 VALUES LESS THAN ('2027-01-01'),
--   PARTITION pmax VALUES LESS THAN (MAXVALUE));

-- 2. PARTISI RANGE ---------------------------------------------------
CREATE TABLE transaksi_range (
  id_transaksi INT NOT NULL AUTO_INCREMENT,
  kode_tiket VARCHAR(50) NOT NULL,
  id_kendaraan INT NOT NULL,
  id_petugas INT NOT NULL,
  id_tarif INT NOT NULL,
  waktu_masuk DATETIME NOT NULL,
  waktu_keluar DATETIME NULL,
  total_biaya DECIMAL(10,0) DEFAULT 0,
  status_parkir ENUM('parkir','selesai') NOT NULL DEFAULT 'parkir',
  PRIMARY KEY (id_transaksi, waktu_masuk),
  UNIQUE KEY uk_tiket (kode_tiket, waktu_masuk)
)
PARTITION BY RANGE COLUMNS(waktu_masuk) (
  PARTITION p2026_10 VALUES LESS THAN ('2026-11-01'),
  PARTITION p2026_11 VALUES LESS THAN ('2026-12-01'),
  PARTITION p2026_12 VALUES LESS THAN ('2027-01-01'),
  PARTITION pmax VALUES LESS THAN (MAXVALUE)
);

INSERT INTO transaksi_range (kode_tiket,id_kendaraan,id_petugas,id_tarif,
  waktu_masuk,waktu_keluar,total_biaya,status_parkir)
SELECT kode_tiket,id_kendaraan,id_petugas,id_tarif,
  waktu_masuk,waktu_keluar,total_biaya,status_parkir
FROM tabel_transaksi;

INSERT INTO transaksi_range (kode_tiket,id_kendaraan,id_petugas,id_tarif,
  waktu_masuk,waktu_keluar,total_biaya,status_parkir) VALUES
('TKT-1001',1,2,1,'2026-10-05 08:10:00','2026-10-05 10:00:00',3000,'selesai'),
('TKT-1002',2,2,2,'2026-10-18 13:30:00','2026-10-18 16:00:00',11000,'selesai'),
('TKT-1004',1,2,1,'2026-12-02 07:45:00','2026-12-02 17:00:00',5000,'selesai'),
('TKT-1005',2,2,2,'2026-12-15 09:00:00','2026-12-15 10:30:00',8000,'selesai'),
('TKT-1006',3,2,1,'2027-01-03 08:00:00',NULL,0,'parkir');

SELECT PARTITION_NAME, PARTITION_DESCRIPTION, TABLE_ROWS
FROM INFORMATION_SCHEMA.PARTITIONS
WHERE TABLE_SCHEMA='manajemen_parkir' AND TABLE_NAME='transaksi_range';

SELECT kode_tiket, waktu_masuk FROM transaksi_range PARTITION (p2026_12);

EXPLAIN PARTITIONS SELECT * FROM transaksi_range
WHERE waktu_masuk >= '2026-11-01' AND waktu_masuk < '2026-12-01';

EXPLAIN PARTITIONS SELECT * FROM transaksi_range;

-- 3. PARTISI LIST ----------------------------------------------------
CREATE TABLE pembayaran_list (
  id_pembayaran INT NOT NULL AUTO_INCREMENT,
  id_transaksi INT NOT NULL,
  tanggal_bayar DATETIME NOT NULL,
  metode_bayar VARCHAR(10) NOT NULL,
  jumlah_bayar DECIMAL(10,0) NOT NULL,
  status_bayar VARCHAR(10) NOT NULL DEFAULT 'pending',
  PRIMARY KEY (id_pembayaran, metode_bayar)
)
PARTITION BY LIST COLUMNS(metode_bayar) (
  PARTITION p_tunai VALUES IN ('tunai'),
  PARTITION p_digital VALUES IN ('qris','e-money')
);

INSERT INTO pembayaran_list
  (id_transaksi,tanggal_bayar,metode_bayar,jumlah_bayar,status_bayar) VALUES
(1,'2026-11-10 10:30:00','tunai',4000,'lunas'),
(2,'2026-11-10 12:00:00','qris',11000,'lunas'),
(4,'2026-10-05 10:00:00','e-money',3000,'lunas');

SELECT PARTITION_NAME, PARTITION_DESCRIPTION, TABLE_ROWS
FROM INFORMATION_SCHEMA.PARTITIONS
WHERE TABLE_SCHEMA='manajemen_parkir' AND TABLE_NAME='pembayaran_list';

-- 3.2 Sengaja gagal (ERROR 1526). Hapus tanda komentar untuk mencoba.
-- INSERT INTO pembayaran_list
--   (id_transaksi,tanggal_bayar,metode_bayar,jumlah_bayar,status_bayar)
-- VALUES (3,'2026-11-10 13:00:00','debit',2000,'lunas');

-- 4. HASH, KEY, LINEAR HASH ------------------------------------------
CREATE TABLE log_gerbang (
  id_log INT NOT NULL AUTO_INCREMENT,
  id_kendaraan INT NOT NULL,
  arah VARCHAR(10) NOT NULL,
  waktu DATETIME NOT NULL,
  PRIMARY KEY (id_log)
) PARTITION BY HASH(id_log) PARTITIONS 4;

INSERT INTO log_gerbang (id_kendaraan,arah,waktu) VALUES
(1,'masuk','2026-11-10 08:00:00'),(2,'masuk','2026-11-10 09:15:00'),
(3,'masuk','2026-11-10 10:15:00'),(1,'keluar','2026-11-10 10:30:00'),
(2,'keluar','2026-11-10 12:00:00'),(1,'masuk','2026-12-02 07:45:00'),
(2,'masuk','2026-12-15 09:00:00'),(1,'keluar','2026-12-02 17:00:00');

SELECT PARTITION_NAME, TABLE_ROWS
FROM INFORMATION_SCHEMA.PARTITIONS
WHERE TABLE_SCHEMA='manajemen_parkir' AND TABLE_NAME='log_gerbang';

CREATE TABLE log_gerbang_key LIKE log_gerbang;
ALTER TABLE log_gerbang_key REMOVE PARTITIONING;
ALTER TABLE log_gerbang_key PARTITION BY KEY(id_log) PARTITIONS 4;

CREATE TABLE log_gerbang_linear LIKE log_gerbang;
ALTER TABLE log_gerbang_linear REMOVE PARTITIONING;
ALTER TABLE log_gerbang_linear PARTITION BY LINEAR HASH(id_log) PARTITIONS 4;

SHOW CREATE TABLE log_gerbang_key\G

-- TAMBAHAN (belum ada di laporan): isi data agar pembagiannya terlihat
INSERT INTO log_gerbang_key SELECT * FROM log_gerbang;
INSERT INTO log_gerbang_linear SELECT * FROM log_gerbang;

SELECT TABLE_NAME, PARTITION_NAME, TABLE_ROWS
FROM INFORMATION_SCHEMA.PARTITIONS
WHERE TABLE_SCHEMA='manajemen_parkir'
  AND TABLE_NAME IN ('log_gerbang_key','log_gerbang_linear');

-- 5. SUBPARTISI ------------------------------------------------------
CREATE TABLE transaksi_sub (
  id_transaksi INT NOT NULL AUTO_INCREMENT,
  kode_tiket VARCHAR(50) NOT NULL,
  id_petugas INT NOT NULL,
  waktu_masuk DATETIME NOT NULL,
  total_biaya DECIMAL(10,0) DEFAULT 0,
  PRIMARY KEY (id_transaksi, waktu_masuk, id_petugas)
)
PARTITION BY RANGE (TO_DAYS(waktu_masuk))
SUBPARTITION BY HASH (id_petugas) SUBPARTITIONS 2 (
  PARTITION p2026_11 VALUES LESS THAN (TO_DAYS('2026-12-01')),
  PARTITION p2026_12 VALUES LESS THAN (TO_DAYS('2027-01-01')),
  PARTITION pmax VALUES LESS THAN MAXVALUE
);

INSERT INTO transaksi_sub (kode_tiket,id_petugas,waktu_masuk,total_biaya) VALUES
('A',1,'2026-11-10 08:00:00',4000),('B',2,'2026-11-10 09:15:00',11000),
('C',1,'2026-12-02 07:45:00',5000),('D',2,'2026-12-15 09:00:00',8000);

SELECT PARTITION_NAME, SUBPARTITION_NAME, TABLE_ROWS
FROM INFORMATION_SCHEMA.PARTITIONS
WHERE TABLE_SCHEMA='manajemen_parkir' AND TABLE_NAME='transaksi_sub';

-- 6. PENANGANAN NULL -------------------------------------------------
CREATE TABLE tes_null (
  id INT NOT NULL,
  kode_tiket VARCHAR(20),
  waktu_keluar DATETIME NULL
)
PARTITION BY RANGE (TO_DAYS(waktu_keluar)) (
  PARTITION p_nov VALUES LESS THAN (TO_DAYS('2026-12-01')),
  PARTITION p_des VALUES LESS THAN (TO_DAYS('2027-01-01')),
  PARTITION pmax VALUES LESS THAN MAXVALUE
);

INSERT INTO tes_null VALUES
(1,'TKT-0001','2026-11-10 10:30:00'),(2,'TKT-0002','2026-11-10 12:00:00'),
(3,'TKT-0003',NULL),(4,'TKT-1004','2026-12-02 17:00:00');

SELECT * FROM tes_null PARTITION (p_nov);

-- 7. PENGELOLAAN PARTISI ---------------------------------------------
-- 7.1 Buat p2027_01 lebih dulu (pecah pmax)
ALTER TABLE transaksi_range REORGANIZE PARTITION pmax INTO (
  PARTITION p2027_01 VALUES LESS THAN ('2027-02-01'),
  PARTITION pmax VALUES LESS THAN (MAXVALUE));

-- Gabungkan
ALTER TABLE transaksi_range REORGANIZE PARTITION p2027_01, pmax INTO (
  PARTITION pmax VALUES LESS THAN (MAXVALUE));

-- Pecah kembali
ALTER TABLE transaksi_range REORGANIZE PARTITION pmax INTO (
  PARTITION p2027_01 VALUES LESS THAN ('2027-02-01'),
  PARTITION pmax VALUES LESS THAN (MAXVALUE));

SELECT PARTITION_NAME, PARTITION_DESCRIPTION, TABLE_ROWS
FROM INFORMATION_SCHEMA.PARTITIONS
WHERE TABLE_SCHEMA='manajemen_parkir' AND TABLE_NAME='transaksi_range';

SELECT kode_tiket, waktu_masuk FROM transaksi_range PARTITION (p2027_01);

-- 7.2 DROP (data di partisi ikut terhapus)
ALTER TABLE transaksi_range DROP PARTITION p2026_10;
SELECT COUNT(*) FROM transaksi_range;

-- 7.3 ADD dan COALESCE
ALTER TABLE pembayaran_list ADD PARTITION (PARTITION p_lain VALUES IN ('debit'));
ALTER TABLE log_gerbang COALESCE PARTITION 2;
ALTER TABLE log_gerbang ADD PARTITION PARTITIONS 2;

-- 7.4 EXCHANGE
CREATE TABLE arsip_nov LIKE transaksi_range;
ALTER TABLE arsip_nov REMOVE PARTITIONING;
ALTER TABLE transaksi_range EXCHANGE PARTITION p2026_11 WITH TABLE arsip_nov;
SELECT COUNT(*) AS di_arsip FROM arsip_nov;
SELECT COUNT(*) AS di_range FROM transaksi_range;

-- 7.5 Pemeliharaan
ALTER TABLE transaksi_range ANALYZE PARTITION p2026_12;
ALTER TABLE transaksi_range CHECK PARTITION p2026_12;
ALTER TABLE transaksi_range REBUILD PARTITION p2026_12;
ALTER TABLE transaksi_range OPTIMIZE PARTITION p2026_12;
SHOW CREATE TABLE transaksi_range\G

-- 8. Backup akhir (di shell Windows, setelah mengetik: exit)
--   mysqldump -u root manajemen_parkir > db_sesudah_partisi.sql
