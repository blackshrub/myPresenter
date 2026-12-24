# Mengganti slide dengan MIDI atau OSC

Pedal, pad, atau keyboard MIDI bisa mengganti slide. Program lain dan tablet bisa melakukannya dengan pesan OSC.

## Menyambungkan alat MIDI

1. Sambungkan alat ke komputer booth.
2. Buka **Pengaturan**.
3. Pilih **Koneksi lain**.
4. Pilih **MIDI dan OSC**.
5. Pilih alat Anda di **Alat MIDI**.
6. Tekan satu tombol di alat itu.
7. Pilih fungsi tombolnya.
8. Ulangi langkah 6 dan 7 untuk tombol lainnya.
9. Tutup **Pengaturan**.

Selama halaman **MIDI dan OSC** terbuka, tombol alat itu dan pesan OSC tidak mengubah layar.

Jika sambungan alat terputus, tombolnya berfungsi lagi setelah alat disambungkan.

## Fungsi yang bisa dipilih

- **Slide berikutnya** dan **Slide sebelumnya** mengikuti rundown.
- **Kartu berikutnya** dan **Kartu sebelumnya** pindah ke kartu lain di rundown.
- “Verse berikutnya”, “Chorus (Reff) berikutnya”, dan bagian lain pindah ke bagian itu di lagu yang sedang tampil. Setelah chorus terakhir, tombol ini kembali ke chorus pertama.
- **Satu tombol untuk tiap slide, mulai dari slide 1** memakai tombol ini dan 31 tombol sesudahnya. Misalnya, jika Anda memilihnya untuk nada 36, nada 38 menampilkan slide 3.
- **Kosongkan slide** dan **Kosongkan semua** mengosongkan layar.

Jika alat itu dimainkan pemusik saat ibadah, nada dan pedal sustain-nya juga mengganti slide. Pakai pedal atau pad tersendiri.

Slide yang Anda siapkan dengan klik kanan hanya berlaku untuk tombol **Lanjut**. Tombol MIDI dan pesan OSC tidak memakainya.

## Menerima pesan OSC

1. Buka **Pengaturan**.
2. Pilih **Koneksi lain**.
3. Pilih **MIDI dan OSC**.
4. Aktifkan **Terima pesan OSC**.
5. Di program lain itu, ketik alamat dan port dari halaman ini.
6. Kirim satu pesan dari program itu.

Halaman ini menampilkan pesan terakhir yang diterima.

Semua perangkat di jaringan ini lalu bisa mengganti slide. OSC hanya untuk jaringan yang Anda percaya.

Windows bisa bertanya satu kali apakah myPresenter boleh memakai jaringan. Pilih “Izinkan”.

## Pesan OSC

- `/mypresenter/next` menampilkan slide berikutnya.
- `/mypresenter/previous` menampilkan slide sebelumnya.
- `/mypresenter/next-card` pindah ke kartu berikutnya.
- `/mypresenter/previous-card` pindah ke kartu sebelumnya.
- `/mypresenter/slide/3` menampilkan slide 3 dari lagu yang sedang tampil.
- `/mypresenter/section/Chorus` pindah ke chorus berikutnya di lagu itu.
- `/mypresenter/clear-text` mengosongkan slide.
- `/mypresenter/clear-all` mengosongkan semua.

Tombol yang mengirim 1 saat ditekan dan 0 saat dilepas mengganti slide satu kali.
