# Memeriksa rundown sebelum ibadah

**Kesiapan** memeriksa rundown di komputer ini. Pemeriksaan tidak mengubah layar yang sedang tayang.

Di **Live**, pemeriksaan mengikuti rundown yang sedang tayang. Di **Edit**, pemeriksaan mengikuti rundown yang Anda buka. Nama rundown terlihat di atas hasil pemeriksaan.

## Menjalankan pemeriksaan

1. Buka rundown di **Edit**.
2. Pilih **Kesiapan** di bilah atas.

Sebelum ibadah, **Edit** memeriksa file dan item pustaka. Pilih ikon masalah pada kartu untuk melihat temuan dan tindakan perbaikannya di **Kesiapan**.

**Edit** memeriksa slide saat layar belum tayang. Hasilnya muncul setelah pemeriksaan selesai. Pilih **Periksa isi** jika Anda ingin langsung memulai pemeriksaan slide.

Saat tayang, pemeriksaan file dan isi pustaka tetap berjalan sendiri setelah rundown berubah. Pemeriksaan tampilan slide tersedia setelah tayangan selesai.

## Memeriksa komputer operator

1. Pilih **Kesiapan** di kanan atas.
2. Jika sebuah layar tertulis **Belum tersambung ke layar**, nyalakan vMix.
3. Jika layar itu memakai TV, pilih sumbernya di TV.
4. Periksa peringatan di **Kesehatan sistem**.
5. Buka **Detail teknis** untuk angka komputer, NDI, dan streaming.

Layar cadangan boleh dibiarkan tanpa penerima. Waktu pemeriksaan mengikuti jam di booth.

Profil OBS tersimpan menunjukkan pengaturan di file. Saran streaming dari profil ini tidak mengubah skor sistem.

**Frame rate** menunjukkan pengaturan yang dapat dibaca. 60 FPS dan 59,94 FPS berbeda. Angka dengan keterangan **tersimpan** berasal dari file pengaturan OBS atau vMix. Periksa angka itu di aplikasi yang Anda pakai.

**Render OBS** menunjukkan jumlah frame yang terlewat saat OBS membuat gambar. Angka ini tersedia setelah sedikitnya 20 detik pengukuran melalui obs-websocket. Pengukuran juga berjalan saat streaming mati.

1. Periksa gambar di OBS.
2. Jika Anda akan melakukan streaming, buka saran untuk streaming OBS di **Kesiapan**.

Jika monitor tidak tersambung, myPresenter tetap menyimpan tujuan layar.

1. Nyalakan proyektor atau monitor.
2. Periksa kabel dan input.
3. Tunggu sampai Windows mendeteksi monitor.
4. Periksa gambar di layar tujuan.

**Waktu per frame** menunjukkan waktu proses untuk 99% frame dalam 10 detik terakhir. Angka ini tidak mencakup waktu sampai gambar muncul di layar fisik. Jika waktu melebihi target, periksa gambar di layar tujuan.

Jika satu frame melebihi target, periksa juga waktu proses frame terlama. Waktu untuk mengambil gambar dari GPU sudah termasuk dalam angka itu.

**Video aktif** menunjukkan jumlah video yang diproses GPU dan CPU. Pemutaran dengan CPU juga bisa berjalan lancar. **Audio lokal** menunjukkan sambungan perangkat. Sebelum ibadah, periksa suara di pengeras suara.

## Membaca hasilnya

Setiap baris menyebut masalahnya dan isi layar saat ibadah jika masalah itu tetap ada. Contohnya:

- baris yang terlalu panjang untuk lower third siaran;
- teks di luar area aman sebuah layar;
- teks di bawah masker LED;
- teks yang sulit terbaca di atas latarnya;
- video, gambar atau font yang tidak ada di komputer ini;
- saran ejaan atau kata untuk Tuhan yang tidak sesuai aturan gereja;
- ayat yang berbeda dari teks Alkitab;
- presentasi yang tidak ada di pustaka atau tidak punya slide. Tombol Lanjut melewati kartu ini.

myPresenter tidak memeriksa kata di file pembicara, seperti PDF, PowerPoint atau Canva.

Bilah atas menampilkan **Siap** atau jumlah hal yang perlu dicek. Pilih tulisan itu untuk membuka **Kesiapan**. Di dalamnya ada skor **Isi** dan skor **Sistem**, dari 0 sampai 100. Kartu hijau bebas temuan. Kartu kuning perlu dilihat. Kartu merah perlu dibetulkan.

Skor isi 100 berarti pemeriksaan tidak menemukan masalah pada kartu. Skor sistem hanya menilai komputer booth.

Satu file yang hilang di beberapa kartu tampil sebagai satu temuan. Satu perbaikan berlaku untuk semua kartu itu, kecuali kartu yang sedang tayang.

## Mengganti file yang hilang

Di komputer booth, cari file asli.

1. Pilih **Temukan file…** pada temuan.
2. Pilih file.

Di Web, gunakan file dari pustaka booth.

1. Pilih **Ganti file** pada temuan.
2. Pilih gambar atau video.
3. Pilih **Ganti file** untuk isi kartu atau **Pakai sebagai latar** untuk latar.
4. Untuk memotong video, buka **Atur pemutaran**.
5. Periksa hasil di **Kesiapan**.

Saat Live, Web hanya memeriksa file dan pustaka. Periksa tampilan slide setelah tayangan selesai.

## Pergi ke slide yang bermasalah

1. Pilih barisnya.

Slide itu tampil di **Edit**. Untuk memperbaiki teksnya, buka lagu itu di **Edit**.

Slide dengan sakelar **Tampil** yang mati tidak tampil saat ibadah.

Jika rundown berubah sesudah pemeriksaan, pilih **Periksa ulang**.

## Memperbaiki teks yang sulit dibaca

1. Di **Kesiapan**, pilih peringatan kontras untuk layar tujuan.
2. Di editor kartu, pilih elemen teks yang ingin Anda perbaiki.
3. Pilih warna pada baris **Warna**.
4. Periksa hasilnya di layar tujuan dalam editor.
5. Pilih **Simpan ke kartu**.

Untuk latar video, waktu di bawah pratinjau menunjukkan adegan yang diperiksa. Jika waktu tidak muncul, pratinjau menampilkan awal video. Menyimpan perubahan pada kartu ini tidak mengubah preset.
