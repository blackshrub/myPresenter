// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'strings.dart';

// ignore_for_file: type=lint

/// The translations for Indonesian (`id`).
class SId extends S {
  SId([String locale = 'id']) : super(locale);

  @override
  String get cueReturnStep => 'Kembali ke';

  @override
  String get cuePlayVideo => 'Putar video';

  @override
  String get cueRestoreStep => 'Tampilkan kembali';

  @override
  String get cueRestoreMusic => 'Musik tetap berjalan';

  @override
  String get cueMusicAgain => 'Musik mulai lagi';

  @override
  String get runIfSkip => 'Perkiraan selesai jika dilewati';

  @override
  String get runSimulate => 'Jika video dilewati';

  @override
  String get runSimulateOnly => 'Hanya perkiraan. Susunan acara tetap sama.';

  @override
  String get runWaitEstimate => 'Lengkapi durasi untuk memperkirakan waktu selesai.';

  @override
  String get signalPath => 'Jalur siaran';

  @override
  String get signalCapture => 'Lihat Program OBS';

  @override
  String get signalNoPreview => 'Pratinjau belum tersedia. Periksa Program di OBS.';

  @override
  String get signalLastPicture => 'Cuplikan Program OBS';

  @override
  String get signalStale => 'Menunggu data terbaru. Periksa koneksi ke mixer.';

  @override
  String get signalSender => 'NDI terkirim';

  @override
  String get signalSenderWait => 'Menunggu bingkai NDI';

  @override
  String get signalSlow => 'NDI tertinggal. Periksa beban booth.';

  @override
  String get signalReceiver => 'Penerima terdeteksi';

  @override
  String get signalReceiverWait => 'Penerima belum terlihat. Periksa sumber di mixer.';

  @override
  String get signalSelect => 'Periksa nama input dan komputer booth.';

  @override
  String get signalUnknown => 'Periksa sumber di Program.';

  @override
  String get signalHidden => 'Sumber tersembunyi. Periksa scene dan grup induknya.';

  @override
  String get signalInvisible => 'Periksa opasitas, skala, dan potongan sumber.';

  @override
  String get signalCamera => 'Program memakai sumber lain. Periksa scene jika slide seharusnya tampil.';

  @override
  String get signalInProgram => 'Sumber ada di Program. Periksa gambar akhir.';

  @override
  String get signalAlpha => 'Preset transparan memerlukan alpha.';

  @override
  String get signalMuted => 'Input dibisukan';

  @override
  String get signalAudio => 'Meter input aktif';

  @override
  String get signalAudioGap => 'Audio terputus di pengirim';

  @override
  String get signalAudioUnknown => 'Periksa audio di tujuan';

  @override
  String get signalChecked => 'Terakhir dibaca';

  @override
  String get signalStalled => 'Belum ada kiriman NDI terbaru. Periksa keluaran.';

  @override
  String get signalTest => 'Uji NDI di Preview';

  @override
  String get signalTestHint => 'Dua bingkai bernomor menggantikan gambar di Preview OBS selama maksimal dua detik.';

  @override
  String get signalVerified => 'Kedua bingkai diterima input OBS';

  @override
  String get signalFailed => 'Belum cocok. Biarkan input di Preview OBS dan periksa penerimanya.';

  @override
  String get signalTesting => 'Memeriksa kedua bingkai…';

  @override
  String get moveStart => 'Pulihkan atau pindah dari komputer lain';

  @override
  String get moveTitle => 'Pindah komputer';

  @override
  String get moveRestore => 'Pulihkan booth ini';

  @override
  String get moveRoutine => 'Cadangan rutin cloud';

  @override
  String get moveBasic => 'Semua teks dan pengaturan, serta media dari ibadah yang dipilih';

  @override
  String get moveFull => 'Pindah lengkap';

  @override
  String get moveFullInfo =>
      'Seluruh pustaka media ikut disalin. Hentikan penyuntingan di komputer lama sampai transfer selesai.';

  @override
  String get moveLan => 'Transfer langsung via LAN';

  @override
  String get moveLanInfo => 'Kedua komputer di jaringan yang sama';

  @override
  String get moveCloud => 'Cloud selama 6 jam';

  @override
  String get moveCloudInfo => 'Satu salinan, berlaku 6 jam setelah unggahan selesai';

  @override
  String get moveLocal => 'Folder lokal atau drive eksternal';

  @override
  String get moveLocalInfo => 'Salin tanpa koneksi internet';

  @override
  String get moveText => 'Pulihkan teks dan pengaturan saja';

  @override
  String get moveTextHint => 'Gunakan cadangan teks terbaru jika media ibadah belum tersedia atau belum diperbarui.';

  @override
  String get moveScope =>
      'Cadangan mencakup lirik, liturgi, rundown, dan pengaturan. Hanya media dari ibadah yang dipilih yang ikut disalin. Simpan salinan media lainnya secara terpisah.';

  @override
  String get moveReceiveLan =>
      'Di komputer lama, buka Pengaturan lalu Impor dan cadangan. Pilih Pindah komputer dan mulai transfer LAN. Masukkan alamat dan kode yang muncul di sana.';

  @override
  String get moveReceiveCloud => 'Masukkan kode pemulihan dari komputer lama. Jika kode hilang, hubungi administrator.';

  @override
  String get moveSendLan =>
      'Mulai transfer di sini. Saat mengatur komputer baru, pilih Transfer langsung via LAN. Biarkan kedua komputer menyala.';

  @override
  String get moveSendCloud =>
      'Saat mengatur komputer baru, pilih Cloud selama 6 jam. Masukkan kode pemulihan. Selesaikan unduhan dalam 6 jam sejak unggahan selesai. Untuk pustaka besar dengan koneksi lambat, gunakan LAN atau drive eksternal.';

  @override
  String get moveFolderOut =>
      'Pilih folder dengan ruang kosong yang cukup. Simpan folder myPresenter-transfer beserta seluruh isinya.';

  @override
  String get moveFolderIn => 'Pilih folder yang berisi myPresenter-transfer di drive Anda.';

  @override
  String get moveReview =>
      'Pustaka dipulihkan. Periksa layar, NDI, dan audio sebelum menyimpan. Keluaran tetap mati sampai Anda menyimpan.';

  @override
  String get moveConfirm =>
      'Setelah verifikasi, komputer ini mengambil alih pencadangan cloud. File lokal di komputer lama tetap ada.';

  @override
  String get moveCode => 'Kode pemulihan';

  @override
  String get moveAddress => 'Alamat dan kode LAN';

  @override
  String get moveBooth => 'ID booth';

  @override
  String get moveMachine => 'ID mesin';

  @override
  String get moveDetails => 'Pengaturan cadangan dan kode pemulihan';

  @override
  String get moveActive => 'Media yang dicadangkan';

  @override
  String get moveAuto => 'Otomatis · Ibadah terdekat';

  @override
  String get moveSync => 'Cadangan cloud';

  @override
  String get moveSyncNow => 'Sinkronkan sekarang';

  @override
  String get moveSaved => 'Media ibadah dicadangkan';

  @override
  String get moveSavedText => 'Teks dan pengaturan tersimpan';

  @override
  String get moveExpires => 'Salinan lengkap tersedia hingga';

  @override
  String get movePreparing => 'Menyiapkan file';

  @override
  String get moveUpload => 'Mengunggah';

  @override
  String get moveSend => 'Mengirim file';

  @override
  String get moveCopy => 'Menyalin file';

  @override
  String get moveDownload => 'Menerima file';

  @override
  String get moveVerify => 'Memeriksa salinan';

  @override
  String get moveRetrying => 'Menyambung kembali secara otomatis';

  @override
  String get moveCloudFull => 'Ruang cloud tidak cukup. Gunakan LAN atau drive eksternal.';

  @override
  String get moveDiskFull => 'Kosongkan ruang di drive tujuan. Coba lagi untuk melanjutkan transfer.';

  @override
  String get moveReady => 'File terverifikasi. Mulai ulang untuk memeriksa keluaran di komputer ini.';

  @override
  String get moveInstalled => 'Mulai ulang myPresenter';

  @override
  String get moveBroadcast => 'Transfer media dijeda saat Live atau saat koneksi siaran aktif atau tidak tersedia.';

  @override
  String get movePaused => 'Sinkronisasi dijeda';

  @override
  String get moveResume => 'Lanjutkan sinkronisasi';

  @override
  String get movePair => 'Masukkan alamat dan kode ini di komputer baru dalam 15 menit.';

  @override
  String get moveDone => 'Transfer selesai';

  @override
  String get moveSynced => 'Sudah tersinkronisasi';

  @override
  String get moveEmpty => 'Belum ada ibadah mendatang. Pilih ibadah untuk menyertakan medianya.';

  @override
  String get moveCancelled => 'Transfer dibatalkan';

  @override
  String get moveBadCode => 'Periksa kode pemulihan. Kode dapat berubah setelah pindah komputer.';

  @override
  String get moveBadPair => 'Periksa alamat dan kode di komputer lama.';

  @override
  String get moveUnavailable => 'Salinan ini tidak tersedia atau sudah kedaluwarsa.';

  @override
  String get moveUnconfigured => 'Cloud belum diatur di komputer ini. LAN dan salinan lokal tersedia.';

  @override
  String get moveDenied =>
      'Komputer ini tidak dapat menyinkronkan booth. Periksa pendaftaran booth bersama administrator.';

  @override
  String get moveMissing => 'Sebagian file media hilang. Periksa file sumber di komputer ini.';

  @override
  String get moveSyncError => 'Periksa koneksi dan ruang kosong. Lalu pilih Sinkronkan sekarang.';

  @override
  String get moveError => 'Transfer belum selesai. Periksa koneksi dan ruang kosong. Coba lagi untuk melanjutkan.';

  @override
  String get moveNetwork => 'Hubungkan kedua komputer ke LAN yang sama lalu coba lagi.';

  @override
  String get moveOccupied => 'Folder ini sudah berisi salinan. Pilih folder lain.';

  @override
  String get moveFolderError => 'Pilih folder yang sudah ada.';

  @override
  String get moveStopped => 'Sinkronisasi tidak berjalan. Buka kembali myPresenter untuk memulainya.';

  @override
  String get moveLoginItems => 'Periksa item masuk';

  @override
  String get moveWaiting => 'Menunggu sinkronisasi';

  @override
  String get moveBegin => 'Mulai transfer';

  @override
  String get moveAccept => 'Pulihkan di komputer ini';

  @override
  String get moveBack => 'Kembali';

  @override
  String get moveBrowse => 'Telusuri';

  @override
  String get moveCopied => 'Disalin';

  @override
  String get moveExists => 'Salinan lengkap sudah tersedia.';

  @override
  String get cueReconnect => 'Periksa tayangan setelah tersambung kembali';

  @override
  String get openCardInEdit => 'Buka di Edit';

  @override
  String get findEmergency => 'layar hitam layar kosong lirik hilang tidak tampil macet darurat';

  @override
  String get findAudio => 'suara volume speaker pengeras suara keluaran mixer';

  @override
  String get suggestedSegment => 'Disarankan';

  @override
  String get libraryUsedHere => 'Sudah dipakai';

  @override
  String get deckClickSlide => 'Pilih slide untuk langsung menayangkannya';

  @override
  String get deckClickTwice => 'Pilih sekali untuk menyiapkan. Pilih lagi untuk menayangkan.';

  @override
  String get deckClickOnly => 'Segmen berikutnya';

  @override
  String get deckEnd => 'Akhir segmen';

  @override
  String deckExcerpt(int start, int end) {
    return 'Slide $start–$end';
  }

  @override
  String get deckVideo => 'Susun slide & video';

  @override
  String get deckVideoImport => 'Impor video…';

  @override
  String get deckVideoHint =>
      'Seret slide atau video ke posisi yang diinginkan. Perubahan otomatis tersimpan di rundown ini.';

  @override
  String deckVideoAfter(int n) {
    return 'Setelah slide $n';
  }

  @override
  String get deckVideoNext => 'Lanjut otomatis saat video selesai';

  @override
  String get deckVideoTarget => 'Pilih slide untuk menyisipkan video setelahnya.';

  @override
  String get deckVideoSearch => 'Cari video';

  @override
  String get deckVideoEmpty => 'Belum ada video di Poster & video.';

  @override
  String get deckVideoFailed => 'Video gagal diimpor. Periksa file lalu coba lagi.';

  @override
  String get deckVideoLive => 'Pindah ke kartu lain sebelum mengubah urutan.';

  @override
  String get slideOrder => 'Susun slide';

  @override
  String get slideOrderHint =>
      'Seret gambar atau gunakan panah. Urutan langsung tersimpan untuk semua kartu yang memakai presentasi ini.';

  @override
  String get slideOrderLive => 'Akhiri tayangan presentasi ini sebelum mengubah urutan.';

  @override
  String get slideOrderRange => 'Kartu ini memakai sebagian slide. Periksa batas halaman setelah menyusun ulang.';

  @override
  String get slideOrderStale => 'Presentasi telah berubah. Tutup lalu buka kembali untuk melihat urutan terbaru.';

  @override
  String slideInitialPosition(String n) {
    return 'Posisi awal $n';
  }

  @override
  String get slideEarlier => 'Pindah ke atas';

  @override
  String get slideLater => 'Pindah ke bawah';

  @override
  String get imageSlides => 'Slide dari gambar';

  @override
  String get imagePick => 'Pilih gambar';

  @override
  String get imageSlidesHint => 'Pilih PNG atau JPG. Setiap gambar menjadi satu slide.';

  @override
  String get imageFailed => 'Gambar ini tidak bisa dibaca. Periksa file sebelum menyimpan.';

  @override
  String get imageDeckName => 'Judul presentasi';

  @override
  String get imageDeckSave => 'Buat presentasi';

  @override
  String get imageDeckSaved => 'Presentasi tersimpan di pustaka.';

  @override
  String get deckStepName => 'Langkah';

  @override
  String get canvaImport => 'Impor dari Canva';

  @override
  String get canvaSyncing => 'Menyinkronkan';

  @override
  String get canvaWaiting => 'Menunggu koneksi. myPresenter akan mencoba lagi secara otomatis.';

  @override
  String get canvaSyncNow => 'Perbarui dari Canva';

  @override
  String get canvaAuto => 'Pembaruan otomatis aktif, termasuk saat tayang.';

  @override
  String get canvaChecking => 'Memeriksa revisi Canva…';

  @override
  String canvaChecked(String time) {
    return 'Sudah terbaru · $time';
  }

  @override
  String canvaUpdated(String time) {
    return 'Revisi diterapkan · $time';
  }

  @override
  String get canvaRetry => 'Canva belum bisa diperiksa. Salinan terakhir tetap tersedia.';

  @override
  String get canvaNoLink => 'Salinan lama ini belum menyimpan tautan. Impor lagi dari Canva.';

  @override
  String get presentationActions => 'Opsi presentasi';

  @override
  String get canvaAddress => 'Remote pembicara';

  @override
  String get phoneShow => 'Tampilkan QR dan tautan';

  @override
  String get phoneHide => 'Tutup kode QR';

  @override
  String get phoneStable =>
      'Alamat tetap untuk presentasi ini. Siapa pun dengan tautan bisa mengontrol slide saat tayang.';

  @override
  String get phoneShort => 'Pindai QR atau ketik alamat ini dalam 2 menit.';

  @override
  String get phoneCopy => 'Salin tautan';

  @override
  String get phoneCopied => 'Tautan disalin';

  @override
  String get phoneCopyFailed => 'Salin alamat di atas.';

  @override
  String get phoneLocalOnly => 'Gunakan jaringan lokal';

  @override
  String get phonePending => 'Tautan belum tersedia. Periksa Akses booth dan koneksi internet.';

  @override
  String get phoneTry => 'Coba lagi';

  @override
  String get canvaAnimation => 'Animasi';

  @override
  String get canvaSaved => 'Tersimpan di booth';

  @override
  String get canvaLink => 'Tautan tampilan publik';

  @override
  String get canvaHint =>
      'Di Canva, pilih Bagikan → Tautan tampilan publik → Salin tautan. Tautan kolaborasi “Siapa saja yang memiliki tautan” tidak dapat dipakai.';

  @override
  String get canvaPrepare => 'Siapkan slide';

  @override
  String get canvaQueued => 'Menunggu giliran di booth';

  @override
  String get canvaValidating => 'Memeriksa tautan publik';

  @override
  String get canvaOpening => 'Membuka presentasi';

  @override
  String get canvaSavingSlides => 'Menyimpan slide';

  @override
  String get canvaSavingMedia => 'Merekam media';

  @override
  String get canvaFinishing => 'Memeriksa slide pembuka';

  @override
  String get canvaSaving => 'Menyimpan ke pustaka';

  @override
  String canvaElapsed(String time) {
    return 'Waktu berjalan $time';
  }

  @override
  String canvaStepsSaved(int count) {
    return '$count langkah tersimpan';
  }

  @override
  String canvaLastUpdate(int seconds) {
    return 'Kabar terakhir dari booth $seconds detik lalu.';
  }

  @override
  String get canvaBackground => 'Lanjutkan di latar belakang';

  @override
  String get canvaReopen => 'Pilih Canva lagi untuk melihat progres atau hasilnya.';

  @override
  String get canvaComplete => 'Canva siap';

  @override
  String get canvaFailed => 'Periksa Canva';

  @override
  String get canvaUnavailable => 'Belum ada konfirmasi dari booth. Periksa koneksi dan pustaka sebelum mencoba lagi.';

  @override
  String get canvaFirstStill =>
      'Slide 1 akan memakai gambar yang tersimpan. Booth belum bisa memastikan animasi atau suaranya.';

  @override
  String get canvaLinkError =>
      'Gunakan tautan tampilan publik Canva. Pilih Bagikan → Tautan tampilan publik → Salin tautan.';

  @override
  String get canvaBrowserError => 'Pastikan Chrome atau Edge bisa dibuka di komputer booth. Coba lagi.';

  @override
  String get canvaStorageError => 'Periksa ruang kosong di komputer booth. Coba lagi.';

  @override
  String get canvaLimitError => 'Presentasi terlalu besar atau lama diproses. Bagi menjadi beberapa presentasi pendek.';

  @override
  String get canvaViewerError =>
      'Sebagian slide belum bisa diverifikasi. Periksa internet dan tautan publik. Untuk video atau materi yang tidak didukung, gunakan kartu media terpisah atau PDF.';

  @override
  String canvaSummary(int pages, int clips) {
    return '$pages slide · $clips klip animasi';
  }

  @override
  String canvaResult(int pages, int steps, int clips) {
    return '$pages halaman · $steps langkah · $clips klip gerak';
  }

  @override
  String canvaReview(String steps) {
    return 'Langkah $steps memakai gambar tersimpan. Periksa gerakan dan suaranya sebelum ibadah.';
  }

  @override
  String get canvaStatic => 'Tidak ada gerakan yang terdeteksi di tampilan publik. Slide memakai transisi booth.';

  @override
  String get canvaReady => 'Presentasi bisa ditayangkan tanpa internet.';

  @override
  String get phonePair => 'Hubungkan HP atau tablet';

  @override
  String get phoneStop => 'Putuskan HP';

  @override
  String get phoneActive => 'HP tersambung';

  @override
  String get phoneScan => 'Gunakan jaringan tepercaya yang sama dengan booth. Pindai dalam 2 menit.';

  @override
  String get phoneProblem => 'Periksa jaringan booth. Hubungkan lagi HP.';

  @override
  String get phoneExpired => 'Kode kedaluwarsa. Hubungkan lagi HP.';

  @override
  String get phoneQr => 'Kode QR untuk presentasi ini';

  @override
  String get deckRemote => 'Remote slide';

  @override
  String get deckEnable => 'Aktifkan remote slide';

  @override
  String get deckStop => 'Matikan remote slide';

  @override
  String get deckRemoteCheck => 'Uji tiap tombol. Slide tetap tayang.';

  @override
  String get deckScope => 'Berlaku di Live dan Edit sampai Anda berpindah kartu';

  @override
  String get deckUnsupported => 'Gunakan remote dengan Page Up dan Page Down. Uji lagi kedua tombol.';

  @override
  String get deckPrevious => 'Slide sebelumnya';

  @override
  String get deckNext => 'Slide berikutnya';

  @override
  String get deckReceived => 'Terdeteksi';

  @override
  String get deckRemoteFirst => 'Slide pertama. Gunakan Page Down.';

  @override
  String get deckRemoteLast => 'Slide terakhir. Gunakan Page Up.';

  @override
  String get deckRemoteOff => 'Pilih Remote slide untuk mengaktifkan Page Up dan Page Down';

  @override
  String get deckRemoteSingle =>
      'Kartu ini hanya berisi satu slide. Gunakan remote untuk presentasi dengan dua slide atau lebih.';

  @override
  String get deckRemoteIdle =>
      'Untuk memakai remote, tayangkan presentasi tanpa pemutaran otomatis. Gunakan ← atau → untuk rundown.';

  @override
  String get deckRemoteUpdate => 'Perbarui aplikasi booth untuk memakai remote slide. Gunakan ← atau → untuk rundown.';

  @override
  String get deckRemoteUnconfirmed => 'Remote nonaktif. Periksa slide yang tayang.';

  @override
  String get deckRemoteActive => 'Remote aktif';

  @override
  String get monitorLastCue => 'Data tayangan terakhir';

  @override
  String get monitorFromBooth => 'Tayangan dari booth';

  @override
  String get undoSpelling => 'Urungkan koreksi';

  @override
  String get draftStorageUnavailable => 'Draf tidak dapat dipulihkan. Simpan sebelum keluar.';

  @override
  String get draftRecoverTitle => 'Buka lirik yang belum disimpan?';

  @override
  String get draftSongTitle => 'Buka draf lagu?';

  @override
  String draftSongBody(String title) {
    return 'Draf Anda berjudul “$title”. Buka salinan terpisah agar versi di booth tetap sama.';
  }

  @override
  String get draftRecoverBody =>
      'Lirik di booth berbeda. Buka teks Anda sebagai draf terpisah untuk membandingkan kedua versi.';

  @override
  String get draftKeepSaved => 'Pakai versi booth';

  @override
  String get draftOpenCopy => 'Buka draf';

  @override
  String get draftRestored => 'Draf dipulihkan di perangkat ini';

  @override
  String get draftUnavailable => 'Sumber sudah berubah. Periksa versi tersimpan.';

  @override
  String get editUndoRemove => 'Pulihkan kartu yang dihapus';

  @override
  String get editUndoDisplay => 'Urungkan perubahan tampilan';

  @override
  String get editUndoClear => 'Pulihkan tayangan sebelumnya';

  @override
  String get editUndoClearAll =>
      'Kembalikan semua yang dikosongkan: slide, latar, musik, pesan Stage, timer dan grafis';

  @override
  String get editUndoTimer => 'Urungkan pengaturan ulang waktu';

  @override
  String get webControlBrief => 'Kendali web';

  @override
  String get show => 'Tayang';

  @override
  String get plan => 'Rencana';

  @override
  String get edit => 'Edit';

  @override
  String get screens => 'Layar';

  @override
  String get search => 'Cari';

  @override
  String get clearSearch => 'Hapus pencarian';

  @override
  String get playlist => 'Rundown';

  @override
  String get live => 'Live';

  @override
  String get next => 'Berikut';

  @override
  String get cleared => 'Dikosongkan';

  @override
  String slides(int n) {
    return '$n slide';
  }

  @override
  String slideOf(int a, int b) {
    return 'Slide $a dari $b';
  }

  @override
  String get emptySlide => 'Slide kosong';

  @override
  String get pictureSlide => 'Slide gambar';

  @override
  String get look => 'Semua output kecuali Stage';

  @override
  String get stage => 'Stage';

  @override
  String get message => 'Pesan ke Stage';

  @override
  String get messageShort => 'Pesan';

  @override
  String get props => 'Grafis';

  @override
  String get timers => 'Timer';

  @override
  String get msgHint => 'Ketik pesan untuk Stage';

  @override
  String get showMsg => 'Tampilkan';

  @override
  String get hideMsg => 'Sembunyikan';

  @override
  String msgOn(String m) {
    return 'Di Stage · “$m”';
  }

  @override
  String get msgOff => 'Tidak ada pesan di Stage';

  @override
  String get noReceiver => 'Belum tersambung ke layar';

  @override
  String receivers(int n) {
    return '$n penerima';
  }

  @override
  String get vmixPgm => 'vMix PGM';

  @override
  String get vmixPvw => 'vMix PVW';

  @override
  String get otherOutputs => 'Output lain';

  @override
  String get audio => 'Audio';

  @override
  String get stop => 'Hentikan';

  @override
  String get play => 'Putar';

  @override
  String get nextTrack => 'Lagu berikutnya';

  @override
  String get noSound => 'Tidak ada audio yang tayang';

  @override
  String get audioPlaylist => 'Daftar trek audio';

  @override
  String get clearTitle => 'Kosongkan lapisan';

  @override
  String get clearAll => 'Kosongkan semua';

  @override
  String get endLive => 'Akhiri Live';

  @override
  String get resetRunBody => 'Progres dan timer akan diatur ulang. Kartu yang dilewati akan dipulihkan.';

  @override
  String get endLiveTitle => 'Akhiri sesi Live ini?';

  @override
  String get endLiveBody =>
      'Layar akan dikosongkan. Audio dan timer Stage akan berhenti. Pembicara bisa mengunggah materi lagi. Progres rundown tetap tersimpan.';

  @override
  String get endLiveTip => 'Hentikan tayangan dan simpan progres rundown';

  @override
  String get endLiveChanged => 'Posisi tayangan berubah. Periksa kartu yang tayang sebelum mengakhiri Live.';

  @override
  String get clearAllEffect => 'Musik dan timer Stage berhenti. Sesi Live tetap berjalan.';

  @override
  String get liveDuration => 'Durasi Live';

  @override
  String get clearMedia => 'Latar';

  @override
  String get clearProps => 'Grafis';

  @override
  String get clearAudio => 'Audio';

  @override
  String get clearMsg => 'Pesan Stage';

  @override
  String get clearSlideFull => 'Kosongkan slide';

  @override
  String get clearMediaFull => 'Kosongkan latar';

  @override
  String get clearPropsFull => 'Kosongkan grafis';

  @override
  String get clearAudioFull => 'Kosongkan audio';

  @override
  String get clearMsgFull => 'Kosongkan pesan Stage';

  @override
  String get clearMore => 'Kontrol layar lainnya';

  @override
  String get start => 'Mulai';

  @override
  String get pause => 'Jeda';

  @override
  String get reset => 'Reset';

  @override
  String over(String t) {
    return 'lewat $t';
  }

  @override
  String get nextBox => 'Berikut';

  @override
  String get endOfPlaylist => 'Akhir rundown';

  @override
  String get keysShow => 'Spasi · Slide berikutnya';

  @override
  String keysType(String field) {
    return 'Mengetik di $field · Esc keluar';
  }

  @override
  String coreMs(int ms) {
    return 'Core $ms ms';
  }

  @override
  String get coreOk => 'Core tersambung';

  @override
  String get coreSlow => 'Menunggu core…';

  @override
  String get coreLost => 'Core tidak menjawab';

  @override
  String get boothAccess => 'Akses booth';

  @override
  String get boothLoading => 'Memuat akses booth…';

  @override
  String get boothAccessFailed => 'Akses booth belum terkonfirmasi. Coba lagi.';

  @override
  String get boothName => 'Nama booth';

  @override
  String get boothNameCheck => 'Gunakan 1–80 karakter';

  @override
  String get boothOff => 'Akses nonaktif. Sesi jarak jauh telah ditutup.';

  @override
  String get boothOnline => 'Online';

  @override
  String get boothWaiting => 'Menunggu gateway';

  @override
  String get boothIdCopied => 'ID disalin';

  @override
  String get boothDevices => 'Perangkat terdaftar';

  @override
  String get boothNoDevices => 'Belum ada perangkat yang memiliki akses ke booth ini.';

  @override
  String get boothDisconnect => 'Putuskan';

  @override
  String boothDisconnectDevice(String device) {
    return 'Putuskan $device';
  }

  @override
  String get boothDisconnectTitle => 'Putuskan perangkat ini?';

  @override
  String boothDisconnectBody(String device) {
    return '$device akan kehilangan akses ke booth ini. Perangkat lain tetap terhubung. Tampilan layar tidak berubah.';
  }

  @override
  String get boothDisconnected => 'Perangkat terputus';

  @override
  String get boothDisconnectFailed => 'Pemutusan belum terkonfirmasi. Periksa daftar perangkat.';

  @override
  String get boothHistory => 'Riwayat akses';

  @override
  String get boothNoHistory => 'Belum ada akses jarak jauh';

  @override
  String boothLocation(String location) {
    return 'Perkiraan lokasi: $location';
  }

  @override
  String get boothUnknownLocation => 'Lokasi tidak tersedia';

  @override
  String get boothMoreHistory => 'Lihat semua sesi';

  @override
  String get boothLessHistory => 'Lihat sesi terbaru';

  @override
  String get boothLocalApi => 'API lokal';

  @override
  String get boothMonitor => 'Pantau';

  @override
  String get webAccessTitle => 'Hubungkan ke booth';

  @override
  String get webAccessHint => 'Di komputer booth, buka Pengaturan > Akses booth untuk melihat kedua kode';

  @override
  String get webAccessId => 'ID akses';

  @override
  String get webAccessPasscode => 'Kode akses';

  @override
  String get webAccessAction => 'Hubungkan';

  @override
  String get webAccessConnecting => 'Menyambungkan…';

  @override
  String get webAccessExpired => 'Sesi berakhir. Masukkan ID akses dan kode akses terbaru untuk tersambung kembali.';

  @override
  String get webAccessRetry => 'Layanan akses tidak dapat dijangkau. Aplikasi mencoba lagi secara otomatis…';

  @override
  String get webAccessRefused => 'Akses ditolak. Periksa ID akses dan kode akses di komputer booth.';

  @override
  String get webMonitorHint => 'Hanya memantau. Ambil kendali untuk mengedit atau mengganti slide.';

  @override
  String get webControlRequestHint => 'Untuk mengedit atau mengganti slide, pilih Pantau, lalu Ambil kendali browser';

  @override
  String get webDisconnect => 'Putuskan koneksi browser ini';

  @override
  String get webDisconnectHint => 'Akhiri sesi ini. Masukkan lagi ID akses dan kode akses untuk tersambung kembali.';

  @override
  String get webTakeControl => 'Ambil kendali browser';

  @override
  String get webTakeControlHint => 'Browser lain akan beralih ke mode Pantau. Booth tetap memegang kendali.';

  @override
  String get webReleaseControl => 'Lepas kendali browser';

  @override
  String get webControlTaken => 'Kendali diambil alih browser lain';

  @override
  String get webControlUnavailable => 'Izin kendali browser belum aktif atau sedang dipakai browser lain';

  @override
  String get boothAllowWebControl => 'Izinkan kendali browser';

  @override
  String get boothAllowWebControlHint =>
      'Satu browser dapat mengendalikan tayangan. Booth tetap memegang kendali penuh.';

  @override
  String get boothControlledFromWeb => 'Browser sedang mengendalikan dari jauh. Booth tetap memiliki kendali penuh.';

  @override
  String get webOperating => 'Mengendalikan';

  @override
  String get webOperatingHint => 'Browser ini dan booth dapat mengendalikan tayangan';

  @override
  String get webReleaseControlHint => 'Kembali memantau dari browser ini. Booth tetap memiliki kendali penuh.';

  @override
  String get boothControlSession => 'Kendali tayangan';

  @override
  String get webAccessWait => 'Akses dibatasi sementara. Coba lagi nanti.';

  @override
  String get webAccessUnavailable => 'Layanan akses tidak tersedia. Coba lagi.';

  @override
  String get webBoothOnline => 'Booth online';

  @override
  String get webLastData => 'Data terakhir. Kontrol tayang dijeda.';

  @override
  String get webBoothLost => 'Terputus';

  @override
  String webLastContact(String time) {
    return 'Respons terakhir pukul $time';
  }

  @override
  String get coreConnecting => 'Menyambung ke core…';

  @override
  String outputsSending(int n) {
    return '$n output mengirim';
  }

  @override
  String withoutReceiver(int n) {
    return '$n tanpa penerima';
  }

  @override
  String viewing(String name) {
    return 'Tayang · $name';
  }

  @override
  String get viewingNone => 'Tidak sedang tayang';

  @override
  String get backToLive => 'Kembali ke Live';

  @override
  String get backToEdit => 'Kembali ke rundown';

  @override
  String get editDiscardText => 'Teks draf belum disimpan';

  @override
  String get editDiscardTitle => 'Buang draf ini?';

  @override
  String get editDiscardBody => 'Judul dan lirik belum disimpan';

  @override
  String get editKeepEditing => 'Lanjut mengedit';

  @override
  String editSongDraft(String shortcut) {
    return 'Draf · $shortcut untuk mengolah atau menyimpan';
  }

  @override
  String get noteSlide => 'Slide dikosongkan';

  @override
  String get noteMedia => 'Latar dikosongkan';

  @override
  String get noteProps => 'Grafis dikosongkan';

  @override
  String get noteAudio => 'Lapisan audio dikosongkan';

  @override
  String get noteMessage => 'Pesan Stage dikosongkan';

  @override
  String get noteAll => 'Semua dikosongkan';

  @override
  String noteLook(String name) {
    return 'Preset aktif · $name';
  }

  @override
  String noteReset(String name) {
    return 'Timer diatur ulang · $name';
  }

  @override
  String get undo => 'Urungkan';

  @override
  String get nothingToUndo => 'Tidak ada yang bisa diurungkan';

  @override
  String get notSent => 'Belum ada konfirmasi. Cek Live sebelum mencoba lagi.';

  @override
  String refused(String why) {
    return 'Tayangan tetap sama. $why';
  }

  @override
  String get lostBanner => 'Koneksi terputus. Menyambungkan ulang…';

  @override
  String goTo(String n) {
    return 'Ke slide $n';
  }

  @override
  String get nothingLive => 'Belum ada tayangan';

  @override
  String get pressSpace => 'Tekan Spasi untuk menayangkan slide pertama';

  @override
  String get notInLibrary => 'Tidak ada di pustaka';

  @override
  String get noPlaylist => 'Belum ada rundown';

  @override
  String get auto => 'Ikuti kartu';

  @override
  String get autoTag => 'Dari kartu';

  @override
  String get autoLookTip => 'Gunakan preset slide atau preset bawaan untuk jenis kontennya';

  @override
  String get kindFullPicture => 'Pengumuman';

  @override
  String get kindLyrics => 'Lirik';

  @override
  String get kindScripture => 'Ayat';

  @override
  String get kindPresentation => 'Khotbah';

  @override
  String nextIn(String time) {
    return 'Dalam $time';
  }

  @override
  String get nextAfterVideo => 'Setelah video';

  @override
  String get noLooks => 'Tidak ada preset tampilan';

  @override
  String get settings => 'Pengaturan';

  @override
  String get tileFit => 'Pas di layar';

  @override
  String get tileSmall => 'Pratinjau kecil';

  @override
  String get tileLarge => 'Pratinjau besar';

  @override
  String get liveEditBar => 'Layar diperbarui saat Anda mengetik';

  @override
  String get mediaItem => 'Media';

  @override
  String get close => 'Tutup';

  @override
  String get keysTitle => 'Tombol';

  @override
  String get moreMessages => 'Pesan lain';

  @override
  String get moreMessagesShort => 'Lainnya';

  @override
  String get moreSongParts => 'Bagian lagu lain';

  @override
  String get laterBuild => 'Belum tersedia';

  @override
  String get stageNote => 'Catatan Stage';

  @override
  String deviceMissing(String device) {
    return 'Perangkat audio $device tidak tersambung. Periksa keluaran suara komputer.';
  }

  @override
  String get defaultDevice => 'Perangkat audio bawaan';

  @override
  String videoSound(String name) {
    return 'Audio video · $name';
  }

  @override
  String get clip => 'Clip';

  @override
  String get clipReset => 'Audio mencapai batas. Atur ulang indikator puncak.';

  @override
  String get level => 'Level output';

  @override
  String get stageOnly => 'Hanya Stage';

  @override
  String get searchEverywhere => 'Cari semua';

  @override
  String get searchHint => 'Cari lagu, ayat, atau menu';

  @override
  String get translation => 'Terjemahan';

  @override
  String get newTestamentOnly => 'Hanya Perjanjian Baru';

  @override
  String verses(int n) {
    return '$n ayat';
  }

  @override
  String firstVerses(int n) {
    return '$n ayat pertama. Tambah kata untuk mempersempit hasil.';
  }

  @override
  String noVerses(String bible, String words) {
    return 'Tidak ada ayat di $bible yang memuat semua kata “$words”. Coba kata yang lebih sedikit.';
  }

  @override
  String notInBible(String bible, String reference) {
    return '$bible hanya berisi Perjanjian Baru. Pilih terjemahan lain untuk “$reference”.';
  }

  @override
  String noSuchVerse(String bible, String reference) {
    return '$bible tidak punya ayat untuk “$reference”. Periksa pasal dan ayatnya.';
  }

  @override
  String get biblesLoading => 'Memuat Alkitab…';

  @override
  String get biblesUnavailable => 'Muat ulang Alkitab';

  @override
  String resumeInterruptedPage(Object number) {
    return 'Kembali ke presentasi · slide $number';
  }

  @override
  String cueInterruptedPage(Object number) {
    return 'Siapkan presentasi · slide $number';
  }

  @override
  String get addScripture => 'Tambah dan siapkan';

  @override
  String get choose => 'Pilih';

  @override
  String get pickPlaylist => 'Pilih rundown terlebih dahulu';

  @override
  String scriptureAdded(String name) {
    return 'Berikutnya di rundown · $name. Tekan Spasi untuk menayangkan.';
  }

  @override
  String noMatch(String query) {
    return '“$query” tidak ditemukan. Coba kurangi kata.';
  }

  @override
  String get kindSong => 'Lagu';

  @override
  String get kindReading => 'Bacaan';

  @override
  String get kindDeck => 'Presentasi';

  @override
  String get kindItem => 'Kartu rundown';

  @override
  String get kindAction => 'Perintah';

  @override
  String kindBible(String bible) {
    return 'Alkitab · $bible';
  }

  @override
  String get notInPlaylist => 'Di luar rundown';

  @override
  String get paletteCue => 'Siapkan';

  @override
  String get paletteViewCard => 'Lihat kartu';

  @override
  String get paletteViewTip => 'Lihat slide tanpa mengubah tujuan Spasi';

  @override
  String get paletteGoesLive => 'Mengubah tayangan';

  @override
  String get paletteCueExisting => 'Siapkan kartu yang ada';

  @override
  String get paletteOpen => 'Siapkan tanpa menambah ke rundown';

  @override
  String get paletteGo => 'Buka';

  @override
  String get findKeys => 'pintasan keyboard tombol cepat shortcut';

  @override
  String get findAddContent => 'tambah isi presentasi slide lagu lirik gambar video poster ayat';

  @override
  String get findLibrary => 'pustaka koleksi lagu lirik media file';

  @override
  String get findPresets => 'preset tampilan desain gaya font warna teks tata letak';

  @override
  String get findOutputs => 'output layar proyektor monitor TV OBS NDI panggung jemaat';

  @override
  String get findStageTimer => 'timer panggung hitung mundur countdown waktu';

  @override
  String get findReadiness => 'periksa kesiapan masalah sistem koneksi';

  @override
  String get findSettings => 'pengaturan setelan atur settings setup';

  @override
  String get findUndo => 'undo batalkan kembalikan urungkan';

  @override
  String get findSegmentMedia =>
      'hitung mundur countdown musik lagu pengiring latar logo media segmen music background';

  @override
  String get findSongOrder => 'reff chorus refrain bait verse bridge ulang urutan';

  @override
  String get findSlideRemote => 'remote clicker presenter pointer hp page up down';

  @override
  String get helpJumpTopic => 'Melompat di dalam lagu';

  @override
  String get helpRemoteTopic => 'Menggunakan remote slide';

  @override
  String get paletteRun => 'Jalankan';

  @override
  String actLook(String name) {
    return 'Terapkan preset · $name';
  }

  @override
  String actTimerStart(String name) {
    return 'Mulai timer · $name';
  }

  @override
  String actTimerPause(String name) {
    return 'Jeda timer · $name';
  }

  @override
  String actTimerReset(String name) {
    return 'Reset timer · $name';
  }

  @override
  String actOpen(String workspace) {
    return 'Buka $workspace';
  }

  @override
  String noteCorrected(int n, String name) {
    return 'Ejaan diperbaiki di $name: $n tempat';
  }

  @override
  String get editArrangement => 'Urutan lagu di pustaka';

  @override
  String get editEveryGroup => 'Ikuti lirik tanpa ulangan';

  @override
  String editAddTo(String group) {
    return 'Tambahkan $group ke urutan';
  }

  @override
  String get editMoveEarlier => 'Pindah ke atas';

  @override
  String get editMoveLater => 'Pindah ke bawah';

  @override
  String get editTakeOut => 'Keluarkan dari urutan';

  @override
  String get editHelp => '[Verse 1] memulai bagian. Baris kosong memulai slide.';

  @override
  String get editLyrics => 'Lirik';

  @override
  String get editName => 'Nama';

  @override
  String get editSaved => 'Tersimpan';

  @override
  String get editSaving => 'Menyimpan';

  @override
  String get planPdfUnavailable =>
      'PDFium tidak tersedia di booth. Minta pengelola booth memperbarui myPresenter, lalu coba lagi.';

  @override
  String get planPdfUnreadable => 'Booth tidak dapat membuka PDF ini. Ekspor ulang lalu pilih file baru.';

  @override
  String get planPdfPassword => 'PDF terkunci. Pilih salinan tanpa kata sandi.';

  @override
  String get planDeckEmpty => 'Tidak ada slide. Pilih file yang berisi slide.';

  @override
  String get editConflict => 'Materi ini berubah di booth. Perubahan Anda belum tersimpan.';

  @override
  String get editUseBooth => 'Pakai versi booth…';

  @override
  String get editUseMine => 'Pakai versi saya…';

  @override
  String get editDiscardDraft => 'Buang perubahan Anda?';

  @override
  String get editDiscardEffect => 'Versi terbaru dari booth akan menggantikan draf ini';

  @override
  String get editReplaceBooth => 'Ganti versi di booth?';

  @override
  String get editReplaceEffect =>
      'Versi ini menimpa perubahan operator lain. Jika presentasi sedang tayang, layar langsung berubah.';

  @override
  String get editReplaceAction => 'Ganti versi booth';

  @override
  String get editReloadFailed => 'Versi booth belum bisa dimuat. Draf Anda masih ada.';

  @override
  String get editHeld => 'Belum tersimpan';

  @override
  String get editNotSaved => 'Offline. Perubahan dikirim saat booth tersambung lagi.';

  @override
  String editRefused(String reason) {
    return 'Tidak tersimpan: $reason';
  }

  @override
  String get editOnAir => 'Layar diperbarui saat Anda mengetik';

  @override
  String editMeaning(String changes) {
    return 'Perubahan ini bisa mengubah makna lagu ($changes). Pilih kata yang ingin dipakai.';
  }

  @override
  String editChange(String before, String after) {
    return '“$before” menjadi “$after”';
  }

  @override
  String get editKeepChange => 'Pakai perubahan saya';

  @override
  String get editPutBack => 'Pulihkan kata semula';

  @override
  String editSuggestion(String before, String after) {
    return 'Saran: “$before” menjadi “$after”';
  }

  @override
  String get editAccept => 'Terima';

  @override
  String get editKeepTyped => 'Pakai teks saya';

  @override
  String editSuggestions(int n, String shortcut) {
    return '$n saran ejaan diberi garis bawah. Tekan $shortcut untuk melihat saran berikutnya.';
  }

  @override
  String editCorrected(String before, String after) {
    return '“$before” diperbaiki menjadi “$after”';
  }

  @override
  String get editPictures => 'Slide ini berupa gambar. Teksnya tidak bisa diedit.';

  @override
  String editNothing(String shortcut) {
    return 'Di Live, pilih kartu. Tekan $shortcut untuk mengedit.';
  }

  @override
  String get editOpening => 'Membuka kartu…';

  @override
  String get editOpenFailed => 'Kartu tidak dapat dibuka. Coba lagi.';

  @override
  String get setlistPaste => 'Tempel daftar lagu';

  @override
  String get setlistTitles => 'Daftar lagu';

  @override
  String get setlistHint =>
      'Masukkan satu judul per baris. Jika ada lirik, beri nomor tiap judul dan tulis lirik di bawahnya.';

  @override
  String get setlistMatches => 'Hasil dari pustaka';

  @override
  String get setlistMatching => 'Mencari lagu…';

  @override
  String get operatorNote => 'Catatan dari myPlan';

  @override
  String get operatorNoteCurrent => 'Catatan untuk kartu ini';

  @override
  String get setlistMissing => 'Tidak ada lagu yang cocok';

  @override
  String get setlistFixTitle => 'Perbaiki judul';

  @override
  String setlistProgress(int ready, int count) {
    return '$ready dari $count lagu siap';
  }

  @override
  String get setlistEmpty => 'Jika ada beberapa versi lagu, pilih versi yang akan dinyanyikan';

  @override
  String get setlistOffline => 'Pustaka tidak terhubung. Periksa sambungan ke booth.';

  @override
  String get setlistUnconfirmed => 'Booth belum mengonfirmasi penambahan lagu. Periksa sambungan dan isi rundown.';

  @override
  String get setlistChoose => 'Pilih versi lagu';

  @override
  String setlistAdd(int count, String segment) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count lagu', one: 'satu lagu');
    return 'Tambah $_temp0 ke $segment';
  }

  @override
  String setlistAdded(int count, String segment) {
    return '$count lagu ditambahkan ke $segment';
  }

  @override
  String get editSlides => 'Slide';

  @override
  String get editPreviewAs => 'Pratinjau sebagai';

  @override
  String get editReviewWrap => 'Periksa baris yang turun';

  @override
  String get editLowerThird => 'Teks turun ke baris baru. Perlebar kotak teks atau bagi slide.';

  @override
  String get editNewSong => 'Buat lagu';

  @override
  String get editNameHint => 'Judul lagu (bawaan dari baris pertama)';

  @override
  String get editLinesPerSlide => 'Baris per slide';

  @override
  String get editPasteHint => 'Tempel atau ketik lirik';

  @override
  String editCorrections(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n perbaikan ejaan',
      zero: 'Tidak ada perbaikan ejaan',
    );
    return '$_temp0';
  }

  @override
  String editSave(String library) {
    return 'Simpan di $library';
  }

  @override
  String get editCancel => 'Batal';

  @override
  String editAddToSegment(String segment) {
    return 'Tambah ke $segment';
  }

  @override
  String get editReflowOptions => 'Pengaturan lirik';

  @override
  String get editReflowAuto => 'Pas di layar';

  @override
  String get editFitSaved => 'Periksa penggalan slide';

  @override
  String get editFitSavedFits => 'Slide muat di layar';

  @override
  String get editFitSavedApply => 'Terapkan penggalan';

  @override
  String get editFitSavedApplied => 'Penggalan slide tersimpan';

  @override
  String get lyricSplitLive =>
      'Slide Live tetap di layar. Pilih ulang slide atau lanjutkan untuk memakai penggalan baru.';

  @override
  String get libraryPosterUnavailable => 'Pratinjau tidak tersedia';

  @override
  String get editFitSavedChanged => 'Lagu atau layar berubah. Periksa lagi penggalan slide.';

  @override
  String get editFitSavedOnAir => 'Terapkan penggalan saat lagu ini selesai tayang';

  @override
  String get editFitSavedPending => 'Simpan lirik dulu';

  @override
  String get editFitSavedFailed => 'Penggalan slide gagal diperiksa. Coba lagi.';

  @override
  String editFitSavedCount(int n) {
    String _temp0 = intl.Intl.pluralLogic(n, locale: localeName, other: 'Tambah $n slide', one: 'Tambah satu slide');
    return '$_temp0';
  }

  @override
  String get editReflowPreparing => 'Memeriksa kata dan menyusun slide';

  @override
  String get editReflowRetry => 'Coba lagi';

  @override
  String editReflowIssue(String section, String screen) {
    return '$section perlu ruang tambahan di $screen.';
  }

  @override
  String get editReflowSongBox => 'kotak lirik';

  @override
  String editSectionChoose(String heading) {
    return 'Bagian mana yang diulang di $heading?';
  }

  @override
  String editSectionAmbiguous(int line, String heading) {
    return 'Baris $line cocok dengan beberapa bagian ($heading). Tambahkan nomor bagian.';
  }

  @override
  String editSectionMissing(int line, String heading) {
    return 'Baris $line merujuk ke $heading. Tambahkan lirik atau perbaiki judul dalam kurung siku.';
  }

  @override
  String editSectionTooManyRepeats(int line) {
    return 'Baris $line mengulang bagian lebih dari 100 kali. Periksa angkanya.';
  }

  @override
  String editGoToLyricLine(int line) {
    return 'Buka baris $line';
  }

  @override
  String get editPasteMissingSegment => 'Segmen tidak tersedia. Pilih segmen lain.';

  @override
  String get liveNextCue => 'Berikutnya';

  @override
  String get healthRateImmediate => 'Frame rate baru langsung berlaku untuk semua output.';

  @override
  String livePrepareSlide(int n) {
    return 'Siapkan mulai slide $n';
  }

  @override
  String liveScreensHidden(String screens) {
    return 'Disembunyikan · $screens';
  }

  @override
  String get editReviewHiddenTip =>
      'Periksa layar tersembunyi. Membuka Tampilan di Live. Semua layar tetap sama. Tekan F12 untuk kembali ke Edit.';

  @override
  String get stagePreparedLocal => 'Stage masih mengikuti Live.';

  @override
  String get livePrepared => 'Disiapkan';

  @override
  String get livePreparedLocal => 'Disiapkan · Layar belum berubah';

  @override
  String get liveSongPointer => 'Klik untuk menayangkan. Klik kanan untuk menyiapkan.';

  @override
  String get editNextOnAir => 'Berikutnya di Live';

  @override
  String get liveStageTimers => 'Timer Stage';

  @override
  String get liveStageTimer => 'Timer Stage';

  @override
  String get setStageTimer => 'Atur timer Stage';

  @override
  String get saveStageTimer => 'Simpan timer';

  @override
  String get removeStageTimer => 'Hapus timer';

  @override
  String get stageTimerSaved => 'Timer Stage tersimpan';

  @override
  String get stageTimerRemoved => 'Timer Stage dihapus';

  @override
  String get segmentStageTimerHint =>
      'Timer mulai saat kartu pertama tayang. Waktu terus berjalan saat lagu atau slide berganti. Jemaat tidak melihat timer ini.';

  @override
  String get segmentStageTimerLive =>
      'Perubahan berlaku saat segmen ini dimulai lagi. Timer yang sedang berjalan tetap sama.';

  @override
  String get stageTimerHint => 'Hanya di Stage';

  @override
  String get stageTimerPaused => 'Dijeda';

  @override
  String get stageTimerEnded => 'Timer Stage berakhir';

  @override
  String get stageTimerEnd => 'Akhiri timer';

  @override
  String get stageTimerStart => 'Mulai timer';

  @override
  String get stageTimerResume => 'Lanjutkan';

  @override
  String get stageTimerHidden => 'Stage disembunyikan';

  @override
  String get stageTimerLength => 'Menit atau menit:detik';

  @override
  String get liveAudio => 'Audio';

  @override
  String get liveStartCue => 'Mulai';

  @override
  String get liveAdvanceCue => 'Lanjut';

  @override
  String get liveAdvanceInEdit => 'Lanjut Live';

  @override
  String get practiceAfterLive => 'Latihan tersedia setelah Live';

  @override
  String get findPractice => 'latihan simulasi coba rehearsal practice';

  @override
  String get spaceKey => 'Spasi';

  @override
  String get liveTextOnly => 'Pratinjau teks saja';

  @override
  String get liveNoPreview => 'Pratinjau tidak tersedia';

  @override
  String liveHiddenCount(int n) {
    return '$n tersembunyi';
  }

  @override
  String get liveEnlarge => 'Perbesar pratinjau';

  @override
  String get liveScreens => 'Layar';

  @override
  String get livePresets => 'Preset';

  @override
  String get liveScreensTip => 'Tampilkan atau sembunyikan isi tiap layar';

  @override
  String get liveVisibility => 'Tampilkan konten di';

  @override
  String livePresetActive(String name) {
    return 'Preset aktif · $name';
  }

  @override
  String get liveCardLayout => 'Tampilan mengikuti kartu';

  @override
  String get liveOutputHidden => 'Isi disembunyikan';

  @override
  String get liveOutputResume => 'Tampilkan slide aktif di layar ini';

  @override
  String get liveOutputHide => 'Sembunyikan isi layar ini';

  @override
  String get liveClickToCue => 'Klik untuk menyiapkan. Klik lagi atau tekan Spasi untuk menayangkan.';

  @override
  String get liveSongClick => 'Pilih bagian atau slide untuk langsung menayangkannya';

  @override
  String liveSectionFromSlide(int n) {
    return 'Tayangkan bagian ini mulai slide $n';
  }

  @override
  String get liveSending => 'Mengirim…';

  @override
  String get liveCancelCue => 'Batalkan persiapan';

  @override
  String get liveReturnCue => 'Ikuti urutan rundown';

  @override
  String get liveTimerSet => 'Atur sisa waktu';

  @override
  String get liveTimerInput => 'Sisa waktu (menit:detik)';

  @override
  String get liveNoTimers => 'Pustaka ini belum berisi timer';

  @override
  String get liveNoTracks => 'Pustaka ini belum berisi musik';

  @override
  String get livePrepareNext => 'Siapkan kartu ini';

  @override
  String get liveTools => 'Alat Live';

  @override
  String get livePrepareMedia => 'Siapkan media';

  @override
  String get liveMediaMeta => 'Gambar atau video';

  @override
  String get liveMediaChoose => 'Pilih file…';

  @override
  String get liveMediaPaste => 'Tempel lokasi file';

  @override
  String get liveMediaPreparing => 'Menyiapkan file…';

  @override
  String get liveMediaPathError => 'Pilih gambar atau video, atau tempel lokasi lengkapnya';

  @override
  String get liveMediaNeedsRundown => 'Buka rundown untuk menambah media';

  @override
  String get liveMediaAddAtEnd => 'Tambah di akhir';

  @override
  String liveMediaAddAfter(String name) {
    return 'Tambah setelah $name';
  }

  @override
  String get orderCard => 'Hanya kartu ini';

  @override
  String get orderTemplate => 'Templat ini';

  @override
  String get orderDrag => 'Seret untuk mengubah urutan';

  @override
  String get orderAdd => 'Tambah bagian';

  @override
  String orderUntitled(int n) {
    return 'Bagian $n';
  }

  @override
  String orderActions(String name, int n) {
    return 'Tindakan untuk $name di urutan $n';
  }

  @override
  String get orderStale => 'Kartu berubah. Buka kembali urutan lagu.';

  @override
  String get orderFailed => 'Urutan gagal disimpan. Coba lagi.';

  @override
  String get orderUnavailable => 'Kartu ini memakai sebagian lagu. Pertahankan slide awal dan akhir.';

  @override
  String get orderLibraryLive => 'Lagu sedang tayang. Ubah urutan bawaan setelah lagu selesai.';

  @override
  String get orderNoSection => 'Ketik [Verse 1] atau [Chorus] di atas lirik';

  @override
  String get orderUnavailableSection => 'Tidak ada slide aktif';

  @override
  String get orderUndo => 'Batalkan perubahan urutan';

  @override
  String orderKey(String key) {
    return 'Tekan $key di Live untuk menuju bagian ini';
  }

  @override
  String livePartKey(String key) {
    return 'Tekan $key untuk langsung menayangkan bagian ini';
  }

  @override
  String get orderSave => 'Menyimpan urutan…';

  @override
  String get lyricOptions => 'Pilihan olah lirik';

  @override
  String get lyricAllHint => 'Ejaan, reff, dan pembagian lirik per slide';

  @override
  String get lyricReviewAllBusy => 'Memeriksa ejaan, reff, dan pembagian lirik';

  @override
  String get lyricReviewBreaksBusy => 'Memeriksa apakah lirik muat di tiap slide';

  @override
  String get lyricReviewWordsBusy => 'Memeriksa ejaan dan referensi';

  @override
  String get lyricReviewCancel => 'Batalkan pemeriksaan';

  @override
  String get lyricReviewCanceled => 'Pemeriksaan dibatalkan. Lirik tetap sama.';

  @override
  String lyricReviewElapsed(int n) {
    return '$n dtk';
  }

  @override
  String get lyricReviewNext => 'Saran berikutnya';

  @override
  String get lyricReviewRerun => 'Lirik berubah. Olah lagi untuk melihat saran baru.';

  @override
  String get lyricReviewApplyBusy => 'Menyimpan pembagian lirik per slide';

  @override
  String get lyricReviewClose => 'Tutup hasil';

  @override
  String get lyricReviewIgnore => 'Pertahankan slide';

  @override
  String get lyricReviewSaveBusy => 'Menyimpan lagu';

  @override
  String get lyricReviewError => 'Sebagian pemeriksaan gagal. Ulangi pemeriksaan.';

  @override
  String get lyricReviewDraft => 'Urutan untuk kartu ini';

  @override
  String lyricDraftReady(int n) {
    return '$n bagian';
  }

  @override
  String get lyricDraftGuide => 'Olah lirik sebelum menyimpan';

  @override
  String get lyricDraftExisting => 'Lagu ini sudah ada di pustaka';

  @override
  String get lyricDraftOriginal => 'Kembalikan lirik awal';

  @override
  String get lyricReviewComplete => 'Selesai diulas';

  @override
  String lyricReviewActions(int n) {
    return '$n usulan perubahan';
  }

  @override
  String get lyricReviewWordingDone => 'Tidak ada usulan perubahan kata';

  @override
  String get lyricReviewPrevious => 'Saran sebelumnya';

  @override
  String get lyricKeep => 'Biarkan';

  @override
  String get orderPick => 'Pilih urutan lain';

  @override
  String get orderForService => 'Urutan lagu';

  @override
  String get orderUseLibrary => 'Ikuti urutan pustaka';

  @override
  String get orderRepeat => 'Ulangi';

  @override
  String get orderLivePending => 'Tersimpan. Live masih memakai urutan sebelumnya.';

  @override
  String get orderKeepLive => 'Tayangkan bagian lain sebelum menghapus bagian yang sedang tayang';

  @override
  String get orderPartsMissing => 'Ada bagian yang hilang. Periksa urutan.';

  @override
  String get libraryAll => 'Semua';

  @override
  String get librarySongs => 'Lagu';

  @override
  String get libraryReadings => 'Ayat Alkitab';

  @override
  String get libraryDecks => 'Presentasi';

  @override
  String get libraryDeckFilter => 'Cari judul atau isi slide';

  @override
  String get librarySeeSlides => 'Lihat slide';

  @override
  String get libraryDeckList => 'Kembali ke daftar presentasi';

  @override
  String get libraryDeckAdd => 'Tambah ke rundown…';

  @override
  String get libraryUseChanged => 'Kartu sudah berubah. Periksa kembali daftarnya.';

  @override
  String libraryLocations(int count) {
    return 'Dipakai di $count kartu';
  }

  @override
  String libraryOpenUse(String name, String segment) {
    return 'Buka $name di $segment';
  }

  @override
  String libraryAlreadyHere(String segment) {
    return 'Sudah ada di $segment';
  }

  @override
  String get libraryOtherCollection => 'Ada di koleksi lain';

  @override
  String get libraryShowMatches => 'Lihat hasil';

  @override
  String libraryInCollection(String collection) {
    return 'Tidak ada hasil di $collection';
  }

  @override
  String get libraryMedia => 'Gambar dan video';

  @override
  String get libraryAddContent => 'Tambah isi';

  @override
  String get presetCompareScreens => 'Bandingkan layar';

  @override
  String get presetOneScreen => 'Tampilkan satu layar';

  @override
  String get presetDetails => 'Lapisan dan gaya';

  @override
  String get presetScope => 'Perubahan berlaku pada slide yang memakai preset ini';

  @override
  String get libraryNoMedia => 'Media tidak ditemukan';

  @override
  String get libraryMediaAtBooth => 'Tambahkan gambar atau video ke pustaka di komputer booth';

  @override
  String get libraryDecksAtBooth => 'Impor PDF atau PowerPoint ke pustaka di komputer booth';

  @override
  String get deckUpload => 'Impor presentasi';

  @override
  String get deckPickAnother => 'Ganti file presentasi';

  @override
  String get deckPickRetry => 'Pilih presentasi';

  @override
  String get deckCardFiles => 'File presentasi';

  @override
  String get deckUnreadable => 'Tidak terbaca';

  @override
  String get deckRetryHint => 'Letak dan judul kartu tetap sama. File lama tetap terlampir.';

  @override
  String get mediaDrop =>
      'Anda juga bisa menaruh gambar atau video MP4 di sini.\nGambar maksimal 24 MB, video maksimal 512 MB.';

  @override
  String get deckDrop => 'Anda juga bisa menaruh file PDF atau PPTX di sini.\nUkuran maksimal 64 MB.';

  @override
  String get deckInSegment => 'Untuk mengunggah PDF atau PowerPoint, buka Tambah isi di segmen tujuan';

  @override
  String deckSending(int progress) {
    return 'Mengunggah $progress%';
  }

  @override
  String get deckScanning => 'Memeriksa file…';

  @override
  String get deckArriving => 'Menunggu komputer booth…';

  @override
  String get deckPreparing => 'Menyiapkan slide…';

  @override
  String deckReady(String name, int count) {
    return '$name · $count slide siap';
  }

  @override
  String get deckInvalid => 'Pilih file PDF atau PPTX. Jika impor PowerPoint gagal, ekspor presentasi sebagai PDF.';

  @override
  String get deckTooLarge => 'Pilih file hingga 64 MB';

  @override
  String get deckRejected => 'Booth tidak dapat menerima file ini. Periksa file lalu coba lagi.';

  @override
  String get deckDelayed => 'Transfer belum terkonfirmasi. Periksa kartu sebelum mencoba lagi.';

  @override
  String get deckNotImported => 'File sudah di booth. Buka kartu untuk mencoba impor lagi.';

  @override
  String get deckUnavailable => 'Layanan unggah tidak tersedia. Coba lagi nanti.';

  @override
  String get libraryMissingFile => 'File hilang';

  @override
  String get libraryPicture => 'Gambar';

  @override
  String get libraryVideo => 'Video';

  @override
  String get libraryLoading => 'Memuat media…';

  @override
  String get librarySearching => 'Mencari…';

  @override
  String get librarySearchFailed => 'Pustaka tidak tersedia. Periksa koneksi booth.';

  @override
  String get libraryChooseSegment => 'Pilih segmen';

  @override
  String get libraryAddSegmentFirst => 'Tambahkan segmen dulu';

  @override
  String get libraryCollections => 'Koleksi media';

  @override
  String get libraryAllCollections => 'Semua koleksi';

  @override
  String get libraryCollection => 'Koleksi';

  @override
  String get libraryNoCollection => 'Tanpa koleksi';

  @override
  String get libraryNewCollection => 'Buat koleksi';

  @override
  String get libraryCollectionName => 'Nama koleksi';

  @override
  String get librarySaveCollection => 'Simpan koleksi';

  @override
  String get libraryCollectionNameError => 'Gunakan 1–80 karakter';

  @override
  String get libraryCollectionSaveError => 'Koleksi gagal disimpan. Coba lagi.';

  @override
  String get practiceTitle => 'Latihan';

  @override
  String get practiceOffer => 'Latihan 5 menit';

  @override
  String get practiceHide => 'Sembunyikan latihan';

  @override
  String get practiceHideTip =>
      'Sembunyikan latihan. Menghilangkan tawaran ini dari Live di komputer ini. Latihan tetap ada di Bantuan.';

  @override
  String get practiceNoOutput => 'Latihan tanpa output';

  @override
  String get practiceClose => 'Tutup latihan';

  @override
  String get practiceSong => 'Lagu latihan';

  @override
  String get practiceVerse1 => 'Verse 1';

  @override
  String get practiceVerse2 => 'Verse 2';

  @override
  String get practiceChorus => 'Chorus';

  @override
  String get practiceLine1 => 'Hari baru telah tiba';

  @override
  String get practiceLine2 => 'Kami datang dengan sukacita';

  @override
  String get practiceLine3 => 'Kami bersyukur bersama';

  @override
  String get practiceLine4 => 'Kasih-Mu menyertai kami';

  @override
  String get practiceStartHint => 'Tekan Spasi, atau pilih Mulai di bawah';

  @override
  String get practiceJumpHint => 'Pilih Chorus di atas deretan slide';

  @override
  String get practiceClearHint => 'Tekan F1, atau pilih Kosongkan semua di bawah';

  @override
  String get practiceDoneHint => 'Tekan Esc untuk menutup latihan';

  @override
  String get libraryPickBackground => 'Pilih latar untuk kartu ini';

  @override
  String get libraryUseBackground => 'Pakai sebagai latar';

  @override
  String get libraryUseSongBackground => 'Pulihkan latar bawaan';

  @override
  String get libraryBackgroundItemMissing => 'Kartu tidak tersedia. Pilih kartu lain.';

  @override
  String get replaceCardBackground => 'Ganti latar';

  @override
  String replaceCardBackgroundFor(String name) {
    return 'Ganti latar di “$name”';
  }

  @override
  String get rundownShowList => 'Tampilkan daftar';

  @override
  String get rundownShowPictures => 'Tampilkan gambar';

  @override
  String editSongSaved(String name) {
    return '$name tersimpan';
  }

  @override
  String get editNoLyrics => 'Pilih Olah lirik untuk melihat slide';

  @override
  String editBackToShow(String shortcut) {
    return 'Kembali ke Live ($shortcut)';
  }

  @override
  String get planLibraries => 'Pustaka';

  @override
  String get planAll => 'Semua';

  @override
  String get planPlaylists => 'Rundown';

  @override
  String get planSearchHint => 'Cari judul atau lirik';

  @override
  String get planSearchField => 'Pencarian pustaka';

  @override
  String get planName => 'Nama';

  @override
  String get planLibrary => 'Pustaka';

  @override
  String get planFirstLine => 'Baris pertama';

  @override
  String get planMatchingLine => 'Baris yang cocok';

  @override
  String get planSlides => 'Slide';

  @override
  String get planAdd => 'Tambah';

  @override
  String planAddTip(String shortcut) {
    return 'Tambahkan setelah pilihan ($shortcut)';
  }

  @override
  String planNoMatch(String q) {
    return '“$q” tidak ditemukan. Coba kurangi kata.';
  }

  @override
  String planFirstOf(int n, int total) {
    return 'Menampilkan $n dari $total. Tambahkan kata untuk mempersempit hasil.';
  }

  @override
  String get planAddSection => 'Tambah segmen';

  @override
  String get planAddNote => 'Tambah catatan Stage';

  @override
  String get planCheck => 'Kesiapan';

  @override
  String readyThings(int n) {
    return '$n hal perlu dicek';
  }

  @override
  String get readyAll => 'Siap';

  @override
  String readyFileMissing(String kind, int cards) {
    String _temp0 = intl.Intl.selectLogic(kind, {'video': 'video', 'other': 'gambar'});
    return '1 $_temp0 hilang di $cards kartu';
  }

  @override
  String get planCheckContentTitle => 'Isi rundown';

  @override
  String get readyUnchecked => 'Isi belum diperiksa';

  @override
  String readyNoScreens(int count) {
    return '$count kartu tanpa slide atau media';
  }

  @override
  String get readyPlaceFile => 'Pasang file';

  @override
  String get readyWaitingFile => 'Menunggu file';

  @override
  String get readyMissingSong => 'Pilih lagu';

  @override
  String get readyUseSong => 'Gunakan lagu ini';

  @override
  String readyFileAvailable(String file) {
    return 'Pasang “$file” ke kartu';
  }

  @override
  String get readyFloor => 'Teks tidak muat pada ukuran minimum. Bagi slide atau perbesar kotak teks.';

  @override
  String get readyMargin => 'Teks melewati area aman.';

  @override
  String readyWrapLine(String line) {
    return '“$line” terpisah ke baris berikutnya.';
  }

  @override
  String get readyContrast => 'Teks sulit dibaca. Ubah warna teks atau latar.';

  @override
  String readyVideoFrame(String time) {
    return 'Latar video pada $time';
  }

  @override
  String readyWrapScreen(String screen, int lines) {
    return '$screen · $lines baris';
  }

  @override
  String get planCheckContent => 'Periksa isi';

  @override
  String readinessSystemScore(String score) {
    return 'Sistem $score';
  }

  @override
  String get planNewSection => 'Segmen baru';

  @override
  String get planSectionField => 'Nama segmen';

  @override
  String get planNoteField => 'Catatan Stage';

  @override
  String get planNoteHint => 'Ketik pengingat untuk tim panggung';

  @override
  String planItems(int n) {
    return '$n kartu';
  }

  @override
  String planHelp(String move, String undo, String add) {
    return '$move Pindah · Delete Hapus · $undo Urungkan · Enter Ubah segmen atau catatan · $add Tambah hasil';
  }

  @override
  String planEmpty(String shortcut) {
    return 'Cari lagu di pustaka. Pilih Tambah atau tekan $shortcut.';
  }

  @override
  String get planPick => 'Pilih hasil atau kartu untuk melihat slide';

  @override
  String get planArrangement => 'Urutan lagu';

  @override
  String planArrangementDefault(String name) {
    return '$name (bawaan lagu)';
  }

  @override
  String get planEveryGroup => 'Ikuti lirik tanpa ulangan';

  @override
  String get planPlays => 'Tampil';

  @override
  String get slideSkipped => 'Tombol Lanjut melewati slide ini';

  @override
  String get planPlaysTip => 'Lanjut melewati slide nonaktif. Ini berlaku di setiap rundown yang memakai lagu ini.';

  @override
  String get planDrag => 'Seret untuk memindahkan';

  @override
  String planRemove(String name) {
    return 'Hapus $name dari rundown';
  }

  @override
  String get planLiveItem => 'Kartu sedang tayang. Kosongkan dulu sebelum menghapusnya dari rundown.';

  @override
  String get planChanged => 'Rundown berubah. Periksa kartu lalu coba lagi.';

  @override
  String get planRestoreGone => 'Kartu tidak bisa dikembalikan. Segmen asal sudah dihapus.';

  @override
  String get planAlreadyRestored => 'Kartu ini sudah ada di rundown';

  @override
  String planRestored(String segment) {
    return 'Kartu kembali ke $segment';
  }

  @override
  String planRemoved(String name, String shortcut) {
    return '$name dihapus dari rundown. Tekan $shortcut untuk mengembalikannya.';
  }

  @override
  String planAdded(String name) {
    return '$name ditambahkan ke rundown';
  }

  @override
  String get planChecking => 'Memeriksa slide…';

  @override
  String get planCheckingFiles => 'Memeriksa file dan pustaka…';

  @override
  String get planFilesClear => 'File dan isi pustaka tersedia';

  @override
  String get planCheckNoSlides => 'Tidak ada slide';

  @override
  String planCheckOk(int slides) {
    return '$slides slide diperiksa. Tidak ada temuan pada isi.';
  }

  @override
  String planCheckSummary(int slides, String seconds) {
    return '$slides slide diperiksa dalam $seconds detik';
  }

  @override
  String get planCheckFailed => 'Pemeriksaan rundown gagal';

  @override
  String get planCheckNoReply => 'Komputer booth belum merespons';

  @override
  String get planCheckBusy => 'Pemeriksaan lain masih berjalan';

  @override
  String get planCheckOld => 'Rundown berubah. Periksa lagi.';

  @override
  String planReadinessCount(int clear, int total) {
    return '$clear dari $total kartu siap';
  }

  @override
  String planReadinessBlocked(int count) {
    return '$count perlu dibetulkan';
  }

  @override
  String planReadinessReview(int count) {
    return '$count perlu dilihat';
  }

  @override
  String get planReadinessPrevious => 'Hasil pemeriksaan sebelumnya';

  @override
  String get planReadinessUnavailable => 'Status rundown belum tersedia';

  @override
  String get planScoreLabel => 'Isi';

  @override
  String planReadinessScore(int score) {
    return 'Skor kesiapan $score dari 100';
  }

  @override
  String get planReadinessScoreHelp =>
      'Kartu siap mendapat nilai penuh dan kartu yang perlu ditinjau mendapat setengah nilai. Kartu bermasalah tidak mendapat nilai.';

  @override
  String get planFindMediaReview => 'Cek tampilan lirik dengan latar baru';

  @override
  String get planRecheck => 'Periksa ulang';

  @override
  String get planFindFile => 'Temukan file…';

  @override
  String planFindItemMedia(String file) {
    return 'Komputer booth tidak menemukan “$file”. Periksa lokasi file.';
  }

  @override
  String get planFindItemMediaSame => 'Komputer booth tidak menemukan file ini. Periksa lokasinya.';

  @override
  String planFindFileFor(String name) {
    return 'Temukan file untuk $name';
  }

  @override
  String planFileRepaired(String name) {
    return 'File $name diperbarui';
  }

  @override
  String planNdiReady(int count) {
    return '$count layar terhubung ke penerima';
  }

  @override
  String planNdiMissing(String screens) {
    return 'Belum tersambung ke layar: $screens.';
  }

  @override
  String get planNdiUnknown => 'Status penerima belum tersedia.';

  @override
  String planSlide(int n) {
    return 'Slide $n';
  }

  @override
  String planFindWrap(String line, String screen, int lines) {
    return '“$line” tidak muat dalam satu baris di $screen. Slide ini tampil dalam $lines baris.';
  }

  @override
  String planFindSafe(int px, String screen) {
    return 'Teks melewati area aman di $screen sejauh $px px. Tepi bisa terpotong.';
  }

  @override
  String planFindMask(int percent, String prop) {
    return '$prop menutupi $percent% teks di layar LED.';
  }

  @override
  String planFindContrast(int lc, int min) {
    return 'Kontras teks $lc. Teks besar perlu minimal $min.';
  }

  @override
  String planFindContrastAt(int lc, String time, int min) {
    return 'Pada $time, kontras teks $lc. Teks besar perlu minimal $min.';
  }

  @override
  String planFindMedia(String file) {
    return 'Komputer booth tidak menemukan “$file”. Slide tampil tanpa file itu.';
  }

  @override
  String get planFindMediaList => 'Komputer booth tidak menemukan file berikut. Slide tampil tanpa file itu.';

  @override
  String planFindFont(String font) {
    return 'Font $font tidak ada. Aplikasi memakai font lain dan melewati pemeriksaan baris dan kontras.';
  }

  @override
  String planFindStageScreen(String layout, String screen) {
    return 'Output tidak tersedia. Tata letak Stage “$layout” menampilkan $screen sebagai gantinya.';
  }

  @override
  String planFindStageScreenNone(String layout) {
    return 'Output tidak tersedia. Bagian ini di tata letak Stage “$layout” tetap kosong.';
  }

  @override
  String planFindSpelling(String before, String after) {
    return '“$before” mungkin seharusnya “$after”.';
  }

  @override
  String planFindSpellingUnsure(String text) {
    return 'Periksa penulisan “$text”.';
  }

  @override
  String planFindPronoun(String before, String after) {
    return 'Kata untuk Tuhan: “$before” ditulis “$after” menurut aturan gereja.';
  }

  @override
  String planFindScripture(String bible) {
    return 'Teks ayat berbeda dari $bible.';
  }

  @override
  String planFindMissing(String name) {
    return '“$name” tidak ada di pustaka. Tombol Lanjut melewati kartu ini.';
  }

  @override
  String planFindEmpty(String name) {
    return '“$name” tidak punya slide aktif. Spasi akan melewatinya.';
  }

  @override
  String get helpTitle => 'Bantuan';

  @override
  String get helpEmergency => 'Darurat';

  @override
  String get helpAsk => 'Tanya';

  @override
  String get helpGuide => 'Panduan';

  @override
  String get helpRun => 'Jalankan';

  @override
  String get helpCancel => 'Batal';

  @override
  String get helpNew => 'Percakapan baru';

  @override
  String get helpClose => 'Tekan Esc untuk menutup Bantuan. Kontrol layar tetap aktif.';

  @override
  String get helpEscCancel => 'Tekan Esc untuk membatalkan perbaikan. Tekan Esc lagi untuk menutup Bantuan.';

  @override
  String get helpOutputKeys => 'F1–F6 · Kontrol layar';

  @override
  String get helpAskField => 'Pertanyaan';

  @override
  String get helpAskHint => 'Tanyakan dalam bahasa Indonesia atau Inggris';

  @override
  String get helpAskIntro =>
      'Asisten mengacu pada panduan dan tayangan. Perubahan hanya berlaku jika Anda memilih Jalankan.';

  @override
  String get helpSuggest1 => 'Bagaimana cara menayangkan ayat Alkitab?';

  @override
  String get helpSuggest2 => 'Bagaimana cara mengurungkan pengosongan layar?';

  @override
  String get helpSuggest3 => 'Bagaimana cara mengirim pesan ke Stage?';

  @override
  String get helpSuggest4 => 'Apa arti bingkai merah dan hijau?';

  @override
  String get helpWriting => 'Menulis jawaban…';

  @override
  String get helpRewriting => 'Memeriksa jawaban…';

  @override
  String get helpNoKeyMac =>
      'Asisten memerlukan kunci Anthropic. Minta admin menyimpannya di Akses Rantai Kunci dengan nama myPresenter dan akun anthropic.';

  @override
  String get helpNoKey =>
      'Asisten memerlukan kunci Anthropic. Minta admin menambahkan “myPresenter/anthropic” di Windows Credential Manager.';

  @override
  String get helpOffline => 'Asisten tidak terhubung. Panduan tetap tersedia.';

  @override
  String get helpRateLimited =>
      'Komputer ini sudah mencapai batas 20 pertanyaan per menit. Tunggu satu menit lalu coba lagi.';

  @override
  String get helpBusy => 'Asisten sedang sibuk. Tanyakan lagi sebentar lagi.';

  @override
  String get helpKeyRejected => 'Anthropic menolak kunci. Minta admin memeriksanya.';

  @override
  String get helpFailed => 'Asisten tidak bisa menjawab. Tanyakan lagi, atau baca panduannya.';

  @override
  String get helpCoreLost => 'Core tidak merespons. Gunakan panduan selama asisten offline.';

  @override
  String get helpProposal => 'Usulan perubahan';

  @override
  String get helpProposalNote => 'Pilih Jalankan untuk menerapkan perubahan';

  @override
  String get helpRestart => 'Berlaku saat myPresenter dimulai lagi';

  @override
  String get helpConfirmRemove => 'Keluarkan kartu ini dari rundown?';

  @override
  String get helpRemoveAnyway => 'Keluarkan kartu';

  @override
  String get helpBlocked => 'Selesaikan konfirmasi di Edit dahulu';

  @override
  String get helpReplaced => 'Usulan baru menggantikan usulan ini';

  @override
  String get helpSettingChanged => 'Pengaturan audio sudah berubah. Minta usulan baru.';

  @override
  String get helpCancelled => 'Dibatalkan. Tidak ada yang berubah.';

  @override
  String helpRan(String what) {
    return 'Selesai: $what';
  }

  @override
  String helpNotDone(String why) {
    return 'Tidak berjalan: $why';
  }

  @override
  String helpActSetLook(String name) {
    return 'Terapkan preset $name. Layar langsung berubah.';
  }

  @override
  String helpActStage(String screen, String name) {
    return 'Ubah $screen ke tata letak $name. Stage langsung berubah.';
  }

  @override
  String helpActScripture(String name) {
    return 'Tambahkan $name setelah kartu yang tayang. Tayangan tidak berubah.';
  }

  @override
  String helpActAdd(String name, int n) {
    return 'Tambahkan $name ke rundown di posisi $n';
  }

  @override
  String helpActMove(String name, int n) {
    return 'Pindahkan $name ke posisi $n di rundown';
  }

  @override
  String helpActRemove(String name) {
    return 'Keluarkan $name dari rundown';
  }

  @override
  String helpActAccept(String before, String after, String name) {
    return 'Ganti “$before” menjadi “$after” di $name';
  }

  @override
  String helpActReject(String before, String name) {
    return 'Biarkan “$before” seperti diketik di $name';
  }

  @override
  String helpActText(int n, String name, String text) {
    return 'Ganti slide $n di $name menjadi “$text”';
  }

  @override
  String helpActSetting(String setting, String before, String after) {
    return 'Ganti $setting dari $before menjadi $after';
  }

  @override
  String helpActStartTimer(String name) {
    return 'Mulai timer $name';
  }

  @override
  String helpActResetTimer(String name) {
    return 'Reset timer $name';
  }

  @override
  String helpActMessage(String text) {
    return 'Tampilkan “$text” di Stage';
  }

  @override
  String helpActShowSlide(int n, String name) {
    return 'Tampilkan lagi slide $n dari $name';
  }

  @override
  String helpActUndo(String name) {
    return 'Urungkan pengosongan terakhir. $name mulai lagi dari awal.';
  }

  @override
  String helpActPrevious(int n, String name) {
    return 'Tayangkan slide sebelumnya · $n dari $name';
  }

  @override
  String get helpSetGain => 'level output (dB)';

  @override
  String get helpSetDelay => 'jeda suara (ms)';

  @override
  String get helpSetOutput => 'perangkat audio';

  @override
  String get helpSetNdi => 'audio di semua output NDI';

  @override
  String get helpEmergencyIntro => 'Apa masalahnya?';

  @override
  String get helpOtherSymptoms => 'Masalah lain';

  @override
  String get helpSymBlack => 'Layar kosong atau hitam';

  @override
  String get helpSymLyrics => 'Lirik hilang di LED atau YouTube';

  @override
  String get helpSymSound => 'Suara tidak keluar';

  @override
  String get helpSymWrong => 'Slide yang tayang salah';

  @override
  String get helpSymStage => 'Stage kosong';

  @override
  String get helpSymFrozen => 'Aplikasi tidak merespons';

  @override
  String get helpSymOther => 'Tulis masalah lain';

  @override
  String get helpWebBooth => 'Untuk pemeriksaan atau usulan perbaikan, tekan F9 di aplikasi booth';

  @override
  String get helpWebBlack =>
      'Periksa slide bertanda Live dan gambar di bawah nama output. Ikon mata dicoret berarti gambar disembunyikan.';

  @override
  String get helpWebLyrics =>
      'Di Live, buka Tampilan. Untuk memeriksa lirik, pilih ikon Pratinjau di samping nama preset. Jika Anda memilih nama preset, tayangan langsung berubah.';

  @override
  String get helpWebSound =>
      'Saat audio diputar, buka Audio di bawah slide untuk memeriksa lagu dan perangkat audio. Jika ada daftar lagu, Anda bisa memilih lagu melalui Alat Live → Audio.';

  @override
  String get helpWebWrong =>
      'Tekan Esc untuk menutup Bantuan. Di Live, pilih kartu di rundown. Klik slide yang benar. Jika klik pertama hanya menyiapkan slide, klik slide itu lagi untuk menayangkannya.';

  @override
  String get helpWebStage =>
      'Di Live, periksa gambar Stage. Jika gambarnya benar, minta operator booth memeriksa sumber sinyal monitor.';

  @override
  String get helpWebFrozen =>
      'Periksa sambungan ke booth. Tunggu hingga slide yang sedang tayang muncul sebelum mengirim perintah lagi.';

  @override
  String helpWebHidden(String screens) {
    return 'Gambar di $screens disembunyikan. Periksa slide yang sedang tayang sebelum menampilkannya dengan ikon mata.';
  }

  @override
  String get helpDescribeField => 'Masalah';

  @override
  String get helpChecking => 'Memeriksa tayangan…';

  @override
  String get helpLooking => 'Mencari penyebab…';

  @override
  String get helpNoCause => 'Penyebab belum ditemukan';

  @override
  String get helpPerson => 'Minta bantuan operator booth';

  @override
  String helpFixed(String what) {
    return 'Beres. $what';
  }

  @override
  String get helpStill => 'Masalah belum selesai. Periksa lagi output.';

  @override
  String get helpFixChanged => 'Tayangan berubah. Pilih kembali masalahnya untuk memeriksa kondisi terbaru.';

  @override
  String get helpOkSlide => 'Slide tayang lagi.';

  @override
  String get helpOkLook => 'Layar menampilkan slide lagi.';

  @override
  String helpOkSound(int db) {
    return 'Suara keluar: pengukur menunjukkan $db dB.';
  }

  @override
  String get helpNoSoundYet => 'Pengukur belum menunjukkan suara. Periksa mixer dan kabelnya.';

  @override
  String helpOkStage(String name) {
    return 'Stage menampilkan $name.';
  }

  @override
  String get helpOkGeneric => 'Tidak ada masalah lain.';

  @override
  String helpCoreAnswers(int ms) {
    return 'Core menjawab dalam $ms ms. myPresenter merespons.';
  }

  @override
  String get helpAskAssistant => 'Tanya asisten';

  @override
  String helpCauseCleared(String name, int n) {
    return 'Slide dikosongkan (F2) · $name, slide $n';
  }

  @override
  String get helpCauseNothing => 'Belum ada yang tayang. Spasi menayangkan slide berikutnya.';

  @override
  String helpCauseLook(String name, String screens) {
    return 'Preset $name menyembunyikan slide di $screens.';
  }

  @override
  String helpCauseReceiver(String name) {
    return '$name belum tersambung ke layar. Periksa input di vMix.';
  }

  @override
  String get helpCauseNoDevice => 'Belum ada perangkat audio. Pilih perangkat di Pengaturan.';

  @override
  String helpCauseDevice(String name) {
    return '$name tidak tersambung. Sambungkan lagi.';
  }

  @override
  String helpCauseGain(int db) {
    return 'Level output $db dB. Itu terlalu pelan untuk terdengar.';
  }

  @override
  String helpCauseAudioCleared(String name) {
    return 'Pengosongan terakhir menghentikan $name.';
  }

  @override
  String get helpCauseNothingSounding => 'Tidak ada lagu atau suara video yang tayang.';

  @override
  String helpCauseOnAir(String name, int n, String line) {
    return 'Sedang tayang: $name, slide $n: “$line”.';
  }

  @override
  String helpCauseStageEmpty(String screen, String name) {
    return 'Layout $name di $screen kosong.';
  }

  @override
  String get helpCauseNoStage => 'Belum ada output Stage. Tambahkan di Output.';

  @override
  String helpCauseLayoutCleared(String screen) {
    return '$screen tidak menampilkan layout.';
  }

  @override
  String get helpGuideSearch => 'Cari di panduan';

  @override
  String get helpGuideField => 'Panduan';

  @override
  String helpGuideNone(String q) {
    return 'Tidak ada hasil untuk “$q”. Coba kurangi kata pencarian.';
  }

  @override
  String helpActAutoLook(String name) {
    return 'Ikuti lagi preset slide dengan $name. Layar langsung berubah.';
  }

  @override
  String helpActAutoStage(String screen, String name) {
    return 'Atur $screen ke tata letak otomatis $name. Stage langsung berubah.';
  }

  @override
  String get planImport => 'Impor presentasi…';

  @override
  String get planImportTitle => 'Impor PDF atau PowerPoint';

  @override
  String get planImportDestination => 'Slide akan disimpan di Pustaka › Presentasi. Tayangan tidak berubah.';

  @override
  String get planImportFile => 'File';

  @override
  String get planImportFileHint => 'Lokasi file PDF atau PowerPoint';

  @override
  String get planImportChoose => 'Pilih…';

  @override
  String get planImportLibrary => 'Pustaka';

  @override
  String get planImportGo => 'Impor';

  @override
  String get planImportClose => 'Tutup';

  @override
  String get planImporting => 'Mengimpor slide…';

  @override
  String pptxSteps(int pages, int steps, int transitions) {
    return '$pages slide · $steps klik animasi · $transitions transisi';
  }

  @override
  String pptxReviewEffects(String pages) {
    return 'Periksa tampilan dan efek di slide $pages. Beberapa efek kompleks dapat disederhanakan.';
  }

  @override
  String get pptxEditor => 'Edit PowerPoint';

  @override
  String get pptxText => 'Teks dan font';

  @override
  String get pptxOutput => 'Gerak dan keluaran';

  @override
  String get pptxAlpha => 'Latar transparan di keluaran alfa';

  @override
  String get pptxAudience => 'Layar jemaat dan Stage tetap menampilkan slide lengkap.';

  @override
  String get pptxFade => 'Pudar';

  @override
  String get pptxWipe => 'Sapu';

  @override
  String get pptxPush => 'Dorong';

  @override
  String get pptxSplit => 'Belah';

  @override
  String get pptxCircle => 'Lingkaran';

  @override
  String get pptxBlinds => 'Tirai';

  @override
  String get pptxKeep => 'Sesuai PowerPoint';

  @override
  String get pptxTransition => 'Transisi slide';

  @override
  String get pptxBuild => 'Efek masuk dan keluar';

  @override
  String get pptxFormat => 'Format objek';

  @override
  String get pptxAddRectangle => 'Tambah persegi panjang';

  @override
  String get pptxEditWords => 'Edit teks';

  @override
  String get pptxMissingMedia =>
      'Media tidak tersedia. Sematkan file di PowerPoint atau sisipkan sebagai kartu terpisah.';

  @override
  String get pptxMissingObject => 'Ada objek yang tidak tampil. Periksa sumber atau pakai PDF untuk slide ini.';

  @override
  String get pptxDiagram => 'Periksa label dan angka. Tata letak diagram disederhanakan.';

  @override
  String get pptxMixed => 'Periksa pemenggalan baris dan format teks.';

  @override
  String get pptxMotionCheck => 'Coba urutan klik. Waktu sebagian efek disederhanakan.';

  @override
  String pptxVideoCount(int videos) {
    String _temp0 = intl.Intl.pluralLogic(videos, locale: localeName, other: '$videos video');
    return '$_temp0';
  }

  @override
  String pptxAudioCount(int audio) {
    String _temp0 = intl.Intl.pluralLogic(audio, locale: localeName, other: '$audio klip audio');
    return '$_temp0';
  }

  @override
  String get pptxEmbeddedHint => 'Gunakan Berikutnya untuk klip yang perlu diklik.';

  @override
  String get pptxLayout => 'Tata letak';

  @override
  String get pptxObject => 'Objek';

  @override
  String get pptxChoose => 'Pilih objek';

  @override
  String get pptxSelect => 'Pilih objek di slide atau dari daftar.';

  @override
  String get pptxMove => 'Seret objek untuk memindahkannya. Seret titik tepi untuk mengubah ukuran.';

  @override
  String get pptxKeys => 'Tombol panah menggeser 1 px. Tahan Shift untuk 10 px atau Ctrl untuk mengubah ukuran.';

  @override
  String get pptxLinked => 'Proporsi tetap';

  @override
  String get pptxRestore => 'Pulihkan posisi dan ukuran';

  @override
  String get pptxShape => 'Bentuk';

  @override
  String get pptxEmpty => 'Tidak ada objek yang bisa diedit di slide ini.';

  @override
  String get pptxFailed => 'Objek di slide ini tidak dapat dibuka. Periksa file dan coba lagi.';

  @override
  String get pptxType => 'Ketik teks';

  @override
  String get pptxLight => 'Putih';

  @override
  String get pptxDark => 'Gelap';

  @override
  String get pptxDelete => 'Hapus objek';

  @override
  String get pptxProtected => 'Objek ini terhubung ke elemen lain. Penghapusan dikunci.';

  @override
  String pptxEnterBox(int page) {
    return 'Isi atau hapus kotak teks kosong di slide $page.';
  }

  @override
  String get pptxWrite => 'File belum tersimpan. Tutup PowerPoint dan periksa izin tulis file.';

  @override
  String get pptxSessionChanged => 'Sesi booth berganti. Salin perubahan Anda sebelum membuka kembali file.';

  @override
  String get pptxChanged => 'File berubah di luar editor. Buka kembali versi terbaru sebelum mengedit.';

  @override
  String get pptxUnsupported => 'Perubahan ini tidak bisa disimpan dengan aman. Urungkan perubahan terakhir.';

  @override
  String get pptxConflict => 'Tersimpan di booth. File di myPlan berubah. Periksa lampiran terbaru.';

  @override
  String get pptxPending => 'Tersimpan di booth. Sinkronisasi myPlan belum dikonfirmasi.';

  @override
  String get pptxLegacy => 'Tersimpan di kartu ini. Slide yang tayang tetap sama.';

  @override
  String get pptxDraft => 'File PPTX diperbarui otomatis di semua sesi yang memakainya. Slide yang tayang tetap sama.';

  @override
  String get pptxSaved => 'PPTX tersimpan. Slide yang tayang tetap sama.';

  @override
  String get pptxOutside => 'Sebagian objek berada di luar slide.';

  @override
  String get pptxLoading => 'Memuat objek slide…';

  @override
  String get pptxImport => 'Impor PowerPoint';

  @override
  String get pptxChecking => 'Memeriksa font…';

  @override
  String pptxDownloading(String family) {
    return 'Mengunduh font $family…';
  }

  @override
  String get pptxRendering => 'Menyiapkan slide';

  @override
  String pptxRendered(int done, int total) {
    return '$done dari $total slide siap';
  }

  @override
  String get pptxSaving => 'Menyimpan presentasi…';

  @override
  String planImportedPdf(int count, String file) {
    return '$file · $count slide dari PDF';
  }

  @override
  String planImportedPowerPoint(int count, String file) {
    return '$file · $count slide dari PowerPoint';
  }

  @override
  String planImportedRenderer(int count, String file) {
    return '$file · $count slide dari myPresenter. Bandingkan dengan aslinya atau gunakan PDF untuk mempertahankan tata letak.';
  }

  @override
  String planImportFont(String font, String slides) {
    return 'Font $font tidak ada. Slide $slides bisa tampak berbeda.';
  }

  @override
  String planImportEmbedded(String fonts) {
    return 'Font dari file, hanya dipakai di myPresenter: $fonts';
  }

  @override
  String planImportFailed(String why) {
    return 'Impor presentasi gagal. $why';
  }

  @override
  String planFindDeckFont(String font, String slides) {
    return 'Font $font tidak ada. Slide $slides bisa tampak berbeda.';
  }

  @override
  String planFindMayDiffer(String file) {
    return 'myPresenter merender “$file”. Cocokkan slide dengan file asli.';
  }

  @override
  String get setGeneral => 'Umum';

  @override
  String get setAppearance => 'Tampilan';

  @override
  String get setOperatorOnly =>
      'Pilihan ini hanya memengaruhi jendela operator. Pengaturan aksesibilitas sistem tetap berlaku.';

  @override
  String get setText => 'Ukuran teks minimum';

  @override
  String get setSystem => 'Sistem';

  @override
  String get setContrast => 'Tingkatkan kontras';

  @override
  String get setMotion => 'Kurangi gerakan';

  @override
  String get setReset => 'Kembalikan ke awal';

  @override
  String get setShortcuts => 'Pintasan';

  @override
  String get setShortcutTitle => 'Pintasan keyboard';

  @override
  String get setModeToggle => 'Beralih antara Live dan Edit';

  @override
  String get setModeHint => 'Saat beralih, draf tetap tersimpan dan tayangan tidak berubah.';

  @override
  String get setModeTab => 'Gunakan Ctrl+Tab untuk beralih antara Live dan Edit';

  @override
  String get setGuideKeys => 'Semua pintasan di Bantuan';

  @override
  String get setOutputKeys => 'Tombol untuk mengosongkan tayangan';

  @override
  String get setStartup => 'Buka myPresenter saat masuk ke komputer';

  @override
  String get setStartupError => 'Pengaturan saat masuk belum berubah. Periksa Item Masuk.';

  @override
  String get setStartupApprove => 'Izinkan myPresenter di Item Masuk.';

  @override
  String setCheckedAt(String time) {
    return 'Terakhir diperiksa · $time';
  }

  @override
  String get setAutoUpdate =>
      'myPresenter mengunduh pembaruan di latar belakang. Anda memilih kapan aplikasi dimulai ulang.';

  @override
  String get setUpdateChannel => 'Jalur pembaruan';

  @override
  String get setInstalledChannel => 'Sesuai instalasi';

  @override
  String get setBetaHint => 'Gunakan versi Beta untuk pengujian dan versi Stabil untuk ibadah.';

  @override
  String get setVersionInfo => 'Pengaturan pembaruan';

  @override
  String get setStable => 'Stabil';

  @override
  String get setOutputs => 'Output';

  @override
  String get setRemote => 'Kendali jarak jauh';

  @override
  String get setBackups => 'Cadangan';

  @override
  String get setAutoLooks => 'Preset otomatis';

  @override
  String get setHelp => 'Bantuan';

  @override
  String get setUpdates => 'Pembaruan';

  @override
  String get setLoading => 'Memuat pengaturan…';

  @override
  String get posterTransition => 'Transisi antarposter';

  @override
  String get posterCut => 'Langsung';

  @override
  String get posterFade => 'Pudar · 0,3 dtk';

  @override
  String get driveImport => 'Impor dari Google Drive';

  @override
  String get driveMedia => 'Gunakan tautan publik ke file PNG, JPG, WebP, atau MP4. Izinkan unduhan.';

  @override
  String get driveImage => 'Gunakan tautan publik ke gambar PNG, JPG, atau WebP. Izinkan unduhan.';

  @override
  String get driveVideo => 'Gunakan tautan publik ke video MP4. Izinkan unduhan.';

  @override
  String get driveImageLimit => 'Pilih gambar PNG, JPG, atau WebP hingga 24 MB.';

  @override
  String get driveVideoLimit => 'Pilih video MP4 hingga 512 MB.';

  @override
  String get driveMediaLimit => 'Pilih gambar PNG, JPG, atau WebP hingga 24 MB atau video MP4 hingga 512 MB.';

  @override
  String get driveMediaBackground => 'File tersedia di pustaka setelah impor selesai.';

  @override
  String get mediaChangeLink => 'Ganti tautan';

  @override
  String get mediaFormat => 'Impor sebagai';

  @override
  String mediaPageCount(int page, int count) {
    return 'Halaman $page dari $count';
  }

  @override
  String mediaDuration(String seconds) {
    return '$seconds dtk';
  }

  @override
  String get mediaImportPoster => 'Impor poster';

  @override
  String get mediaImportVideo => 'Impor video';

  @override
  String get mediaCanvaHelp => 'Di Canva, buka Bagikan dan salin Tautan tampilan publik.';

  @override
  String get mediaShelfEmpty => 'Belum ada poster atau video';

  @override
  String get canvaMedia => 'Media dari Canva';

  @override
  String get canvaPagesCheck => 'Periksa halaman';

  @override
  String get canvaMediaSetup => 'Minta admin mengaktifkan media Canva di server myPlan.';

  @override
  String get canvaPoster => 'Poster';

  @override
  String get canvaVideo => 'Video';

  @override
  String get canvaAudioTrack => 'Dengan trek audio';

  @override
  String get canvaSilent => 'Tanpa trek audio';

  @override
  String get canvaNoClip => 'Gerakan belum terverifikasi. Pilih halaman lain atau impor MP4.';

  @override
  String get canvaFinalImage => 'JPG · Gambar diam';

  @override
  String get canvaEarlier => 'Halaman sebelumnya';

  @override
  String get canvaLater => 'Halaman berikutnya';

  @override
  String get canvaMediaFailure => 'Halaman belum bisa disiapkan. Periksa tautan atau impor file JPG atau MP4.';

  @override
  String get driveLink => 'Tautan file Google Drive';

  @override
  String get driveHint => 'Gunakan PDF atau PPTX yang bisa diunduh publik. Google Slides diimpor sebagai PDF.';

  @override
  String get driveCheck => 'Memeriksa akses dan menyiapkan file…';

  @override
  String get driveReceive => 'Menerima file di booth';

  @override
  String get driveLinkError => 'Tempel tautan ke satu file Google Drive.';

  @override
  String get driveAccess =>
      'Di Google Drive, pilih Bagikan. Atur akses ke Siapa saja yang memiliki link dan Pelihat. Izinkan unduhan.';

  @override
  String get driveFileError =>
      'Pilih PDF atau PPTX yang dapat dibuka, maksimal 64 MB. Jika ekspor Google Slides gagal, bagikan file PDF atau PPTX.';

  @override
  String get driveBusy => 'Server sedang sibuk. Coba lagi nanti.';

  @override
  String get driveChanged => 'File berubah saat diimpor. Periksa tautan dan coba lagi.';

  @override
  String get driveUnavailable => 'Google Drive tidak terjangkau. Periksa koneksi booth ke myPlan.';

  @override
  String get driveSetup => 'Minta admin mengaktifkan Google Drive di server myPlan.';

  @override
  String get studioStreaming => 'Sedang siaran';

  @override
  String get studioStreamOff => 'Siaran mati';

  @override
  String get studioRecording => 'Merekam';

  @override
  String get studioRecordOff => 'Tidak merekam';

  @override
  String get studioRecordPaused => 'Rekaman dijeda';

  @override
  String get studioReconnecting => 'Menghubungkan ulang…';

  @override
  String get studioNdiActive => 'NDI myPresenter aktif';

  @override
  String get studioNdiIdle => 'NDI myPresenter siaga';

  @override
  String get studioSkipped => 'Frame terlewat';

  @override
  String get studioCongestion => 'Kemacetan jaringan';

  @override
  String get setStudioLead => 'Kesiapan memeriksa koneksi ini. Kosongkan alamat untuk melewati pemeriksaan.';

  @override
  String get setStudioVmix => 'Alamat API vMix';

  @override
  String get setStudioVmixError =>
      'Gunakan alamat HTTP seperti http://127.0.0.1:8088/api. Jangan sertakan kata sandi atau parameter pencarian.';

  @override
  String get setStudioObs => 'Komputer OBS';

  @override
  String get setStudioObsError => 'Masukkan nama komputer atau alamat IPv4. Isi port secara terpisah.';

  @override
  String get setStudioPort => 'Port WebSocket';

  @override
  String get setStudioPasswordMac =>
      'Jika OBS memerlukan kata sandi, simpan di Akses Rantai Kunci dengan nama myPresenter dan akun obs.';

  @override
  String get setStudioPassword =>
      'Jika OBS memerlukan kata sandi, simpan sebagai myPresenter/obs di Windows Credential Manager pada komputer ini';

  @override
  String get setAfterLive => 'Tersedia setelah sesi Live berakhir.';

  @override
  String get setDiscardTitle => 'Buang perubahan pengaturan?';

  @override
  String get setDiscardHint => 'Booth akan tetap memakai pengaturan saat ini';

  @override
  String get setPending => 'Belum diterapkan';

  @override
  String get setEditing => 'Lanjut mengedit';

  @override
  String get frCheckSaving => 'Menyimpan pengaturan…';

  @override
  String get frKeepLibrary => 'Pertahankan pustaka';

  @override
  String get frKeepLibraryHint => 'Untuk mengganti pustaka, buka Pengaturan > Impor dan cadangan';

  @override
  String get frKeepOutputs => 'Pertahankan output saat ini';

  @override
  String get frOutputsReplace =>
      'Penetapan layar ini akan mengganti output saat ini. Perubahan ini dapat memengaruhi preset tampilan.';

  @override
  String get frCheckKept => 'Pustaka tetap seperti semula';

  @override
  String get frRoleChange => 'Ubah output';

  @override
  String get frCheckPending => 'Tunggu impor selesai sebelum mengubah penyiapan';

  @override
  String get healthLocalOnly => 'Buka Kesiapan di komputer booth untuk menerapkan atau membatalkan perbaikan';

  @override
  String get healthOffline => 'Pemeriksaan sistem belum tersedia. Sambungkan kembali ke booth.';

  @override
  String frRemoveOutput(String name) {
    return 'Hapus $name';
  }

  @override
  String get frSaveImport => 'Simpan dan impor';

  @override
  String get frSave => 'Simpan pengaturan';

  @override
  String get frRetrySave => 'Coba simpan lagi';

  @override
  String get setLibrary => 'Impor dan cadangan';

  @override
  String get setRestoring => 'Memulihkan pustaka…';

  @override
  String get setBackupSettings => 'Pengaturan cadangan';

  @override
  String get setAllBackups => 'Lihat semua cadangan';

  @override
  String get setFewerBackups => 'Lihat empat terbaru';

  @override
  String get setDetails => 'Kunci asisten dan lokasi file pengaturan';

  @override
  String get setTokenTitle => 'Ganti token API?';

  @override
  String get healthHideSteps => 'Tutup langkah';

  @override
  String get boothEnable => 'Izinkan akses jarak jauh';

  @override
  String get setStudio => 'Koneksi studio';

  @override
  String get setGroupComputer => 'Komputer ini';

  @override
  String get setGroupOperator => 'Operator';

  @override
  String get setWhereMac => 'Pengaturan tersimpan di ~/Library/Application Support/myPresenter/settings.json';

  @override
  String get setWhere => 'Tersimpan di komputer ini, di %LOCALAPPDATA%\\myPresenter\\settings.json';

  @override
  String get setLanguage => 'Bahasa';

  @override
  String get setTextSizeMac =>
      'Untuk mengubah ukuran teks, buka Pengaturan Sistem > Aksesibilitas > Layar > Ukuran teks';

  @override
  String get setTextSize => 'Untuk mengubah ukuran teks, buka Pengaturan Windows > Aksesibilitas > Ukuran teks';

  @override
  String get setClick => 'Saat klik slide di Live';

  @override
  String get setClickLive => 'Langsung tayang';

  @override
  String get setClickCue => 'Siapkan, lalu Spasi';

  @override
  String get setJumpLetters => 'Tayangkan bagian lagu dengan tombol huruf';

  @override
  String get setJumpHint =>
      'Di Live, tekan C untuk langsung menayangkan refrein berikutnya atau V untuk bait berikutnya';

  @override
  String get setAgain => 'Ulangi penyiapan';

  @override
  String get setAgainHint => 'Pustaka tetap tersimpan. Anda bisa mempertahankan output saat mengulang penyiapan.';

  @override
  String get setLocked =>
      'Ibadah berlangsung. Buka kunci untuk mengedit, lalu pilih Terapkan untuk mengubah pengaturan aktif.';

  @override
  String get setUnlock => 'Buka kunci';

  @override
  String get setApply => 'Terapkan';

  @override
  String get setDiscard => 'Buang perubahan';

  @override
  String get setDevice => 'Perangkat output';

  @override
  String get setDeviceDefault => 'Output audio bawaan';

  @override
  String get setDeviceNone => 'Tanpa audio lokal';

  @override
  String setDeviceGone(String name) {
    return '$name (tidak tersambung)';
  }

  @override
  String get setChannels => 'Kanal';

  @override
  String get setGain => 'Gain (dB)';

  @override
  String get setDelay => 'Tunda (ms)';

  @override
  String setRange(String min, String max) {
    return 'Ketik angka dari $min sampai $max';
  }

  @override
  String get setNdiAudio => 'Kirim audio melalui NDI';

  @override
  String get ndiTrademark => 'NDI® adalah merek dagang terdaftar milik Vizrt NDI AB.';

  @override
  String get ndiWebsite => 'Buka ndi.video di browser';

  @override
  String get setNdiAudioHint => 'Matikan jika vMix menerima audio dari mixer agar suara tidak ganda.';

  @override
  String get setTestTone => 'Putar suara uji';

  @override
  String get setTestToneHint =>
      '1 kHz pada -18 dBFS selama 2 detik, hanya ke perangkat yang dipilih. Periksa mixer dulu.';

  @override
  String get setTonePlayed => 'Suara uji diputar';

  @override
  String get setToneNoDevice => 'Perangkat audio tidak tersedia. Pilih perangkat yang tersambung lalu coba lagi.';

  @override
  String get setOutputsBody => 'Atur output, preset tampilan, dan tata letak Stage di Layar';

  @override
  String get setOpenScreens => 'Buka Layar';

  @override
  String get setRemoteBody =>
      'Aplikasi lain dapat mengendalikan myPresenter melalui API. Hanya aplikasi di komputer lain yang perlu token.';

  @override
  String get setWho => 'Siapa yang bisa tersambung';

  @override
  String get setThisComputer => 'Komputer ini saja';

  @override
  String get setNetwork => 'Izinkan jaringan lokal';

  @override
  String get setAddress => 'Alamat API';

  @override
  String get setToken => 'Token';

  @override
  String get setShowToken => 'Tampilkan';

  @override
  String get setHideToken => 'Sembunyikan';

  @override
  String get setCopy => 'Salin';

  @override
  String get setNewToken => 'Ganti token';

  @override
  String get setNewTokenHint =>
      'Aplikasi yang memakai token lama akan terputus. Masukkan token baru untuk menyambungkannya lagi.';

  @override
  String get setTokenMade => 'Token diganti. Perbarui token di setiap aplikasi yang terhubung.';

  @override
  String get setCopied => 'Token disalin';

  @override
  String get setBackupFolder => 'Folder';

  @override
  String get setBackupDefault =>
      'Kosongkan folder untuk memakai D:\\mypresenter\\backups. Jika drive D: tidak ada, cadangan disimpan di sebelah pustaka.';

  @override
  String get setBackupKeep => 'Cadangan yang disimpan';

  @override
  String get setBackupWhen => 'myPresenter membuat cadangan saat aplikasi dibuka dan setiap malam pukul 00.00';

  @override
  String get setAutoOn => 'Sesuaikan preset dan tata letak Stage dengan isi slide';

  @override
  String get setAutoBody =>
      'Preset slide diutamakan, lalu preset di Live. Jika keduanya tidak tersedia, aplikasi memakai preset bawaan sesuai isi slide.';

  @override
  String setAutoFromLibrary(String name) {
    return '$name (dari pustaka)';
  }

  @override
  String get setAutoNone => 'Tidak berubah';

  @override
  String setAutoPictures(String screen) {
    return 'Gambar dan video di $screen';
  }

  @override
  String setAutoPicturesHint(String screen) {
    return 'Tata letak Stage untuk $screen saat slide hanya berisi gambar atau video';
  }

  @override
  String get setHelpKey => 'Kunci asisten terpasang';

  @override
  String get setHelpNoKey => 'Asisten perlu kunci Anthropic.';

  @override
  String get setHelpWhereMac => 'Di Akses Rantai Kunci, simpan kunci dengan nama myPresenter dan akun anthropic.';

  @override
  String get setHelpWhere => 'Simpan kunci sebagai myPresenter/anthropic di Windows Credential Manager';

  @override
  String setVersion(String v) {
    return 'Versi $v';
  }

  @override
  String setUpdateReady(String v) {
    return 'Versi $v sudah diunduh dan siap dipasang';
  }

  @override
  String setUpdateError(String why) {
    return 'Pemeriksaan terakhir tidak selesai: $why';
  }

  @override
  String setNotSaved(String why) {
    return 'Tidak tersimpan: $why';
  }

  @override
  String get setCoreLost => 'Core tidak merespons. Pengaturan tidak dapat dimuat atau disimpan.';

  @override
  String get frTitle => 'Siapkan komputer ini';

  @override
  String get frStepLanguage => 'Bahasa dan pustaka';

  @override
  String get frStepDisplays => 'Layar';

  @override
  String get frStepOutputs => 'Output';

  @override
  String get frStepAudio => 'Audio';

  @override
  String get frStepLibrary => 'Pustaka';

  @override
  String get frStepCheck => 'Ringkasan';

  @override
  String get frTryTip => 'Latihan dengan slide contoh. Layar jemaat dan siaran tetap aman.';

  @override
  String get frChooseStart => 'Pilih pustaka';

  @override
  String get frRoom => 'Susunan layar';

  @override
  String get frLocal => 'Hanya operator';

  @override
  String get frProjector => 'Operator dan layar jemaat';

  @override
  String get frTwoScreens => 'Operator, layar jemaat, dan Stage';

  @override
  String get frLaptop => 'Satu layar terdeteksi. Perluas desktop untuk memakai proyektor.';

  @override
  String get frReserve => 'Sisakan satu layar untuk operator';

  @override
  String frOperatorHere(int n) {
    return 'Gunakan layar $n untuk operator';
  }

  @override
  String get frDisplayTools => 'NDI dan laju bingkai';

  @override
  String get frDisplayRate => 'Laju bingkai';

  @override
  String get frLocalSummary => 'Siap untuk latihan. Output layar jemaat, Stage, dan NDI nonaktif.';

  @override
  String get frFirstService => 'Di Live, pilih Tambah rundown. Gunakan pola ibadah atau tambahkan segmen sendiri.';

  @override
  String get frReturnSetup => 'Kembali ke pengaturan';

  @override
  String get frNdiNameError => 'Beri nama berbeda pada setiap output NDI';

  @override
  String get frWelcome => 'Selamat datang di myPresenter';

  @override
  String get frWelcomeBody => 'Pilih pustaka. Pengaturan output hasil impor dapat diubah di Edit.';

  @override
  String frStepOf(int n, int total) {
    return 'Langkah $n dari $total';
  }

  @override
  String frBack(String step) {
    return 'Kembali: $step';
  }

  @override
  String frNext(String step) {
    return 'Lanjut: $step';
  }

  @override
  String get frStart => 'Mulai myPresenter';

  @override
  String frDisplaysBody(int n) {
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String nString = nNumberFormat.format(n);

    return 'myPresenter menemukan $nString layar. Pilih fungsi setiap layar.';
  }

  @override
  String get frNoDisplays => 'Tidak ada layar yang terdeteksi. Output tetap bisa dikirim lewat NDI.';

  @override
  String frDisplayN(int n) {
    return 'Layar $n';
  }

  @override
  String get frMain => 'Layar utama';

  @override
  String get frRoleOperator => 'Operator';

  @override
  String get frRoleAudience => 'Layar jemaat';

  @override
  String get frRoleStage => 'Stage';

  @override
  String get frRoleUnused => 'Tidak dipakai';

  @override
  String get frIdentify => 'Identifikasi layar';

  @override
  String get frIdentifyHint => 'Tampilkan nomor layar selama 3 detik';

  @override
  String get frIdentifyLive => 'Konten sedang tayang. Kosongkan output sebelum menampilkan nomor layar.';

  @override
  String get frNdiYes =>
      'Runtime NDI terpasang, jadi output juga bisa dikirim ke vMix, OBS, atau program lain lewat jaringan';

  @override
  String get frNdiNo => 'NDI belum tersedia di komputer ini. Periksa runtime NDI sebelum menghubungkan mixer.';

  @override
  String get frAddNdi => 'Tambah output NDI';

  @override
  String get frMixerRate => 'Frame rate mixer';

  @override
  String get frNoOutputs => 'Belum ada output. Pilih monitor untuk layar jemaat atau Stage, atau tambah output NDI.';

  @override
  String get frImportNote => 'Impor mengganti pengaturan output';

  @override
  String get frAudioBody => 'Pilih perangkat untuk memutar musik dan suara video';

  @override
  String get frToneHint => 'Periksa mixer dulu. Nada 1 kHz berbunyi selama 2 detik.';

  @override
  String get frNdiActive => 'Audio melalui NDI aktif';

  @override
  String get frAudioControls => 'Kanal, gain, dan tunda';

  @override
  String get frLibImport => 'Impor dari ProPresenter';

  @override
  String frLibFound(String path, int n) {
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String nString = nNumberFormat.format(n);

    return 'Ditemukan di $path: $nString presentasi. Media tetap di tempatnya.';
  }

  @override
  String get frLibChoose => 'Pilih folder ProPresenter yang berisi folder Libraries. Biarkan media di tempatnya.';

  @override
  String setImportFolder(String folder) {
    return 'Ganti pustaka dengan presentasi dari $folder?';
  }

  @override
  String get setBackupBeside => 'Kosongkan folder untuk menyimpan cadangan di sebelah pustaka.';

  @override
  String get frLibNotFound => 'Tidak ada folder ProPresenter di komputer ini (Documents\\ProPresenter).';

  @override
  String get frLibTest => 'Gunakan pustaka uji';

  @override
  String get frLibTestBody => 'Unduh salinan pustaka gereja. Perubahan hanya tersimpan di komputer ini.';

  @override
  String get frCheckTestLoading => 'Pustaka sedang diunduh. Unduhan berlanjut setelah aplikasi dibuka.';

  @override
  String get frCheckOutputsTest => 'Output dari pustaka gereja. Ubah di Edit > Output.';

  @override
  String get frLibEmpty => 'Mulai kosong';

  @override
  String get frLibEmptyBody => 'Atur layar, lalu buat rundown dari pola ibadah atau susun sendiri di Edit';

  @override
  String get frCheckSaved => 'Pengaturan tersimpan di komputer ini';

  @override
  String frCheckNotSaved(String why) {
    return 'Pengaturan tidak tersimpan: $why';
  }

  @override
  String frCheckOutputs(int n, String names) {
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String nString = nNumberFormat.format(n);

    return '$nString output: $names';
  }

  @override
  String get frCheckNoOutputs => 'Belum ada output. Tambahkan di Edit > Output.';

  @override
  String get frCheckOutputsPP => 'Output dari ProPresenter. Ubah di Edit > Output.';

  @override
  String frCheckTone(String device) {
    return 'Audio: $device. Suara uji diputar.';
  }

  @override
  String frCheckNoTone(String device) {
    return 'Audio: $device. Suara uji belum diputar.';
  }

  @override
  String get frCheckImporting => 'Impor dari ProPresenter sedang berlangsung. Impor berlanjut setelah aplikasi dibuka.';

  @override
  String frCheckImported(int n) {
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String nString = nNumberFormat.format(n);

    return 'Pustaka: $nString presentasi diimpor';
  }

  @override
  String frCheckImportFailed(String why) {
    return 'Pustaka: tidak diimpor. $why';
  }

  @override
  String get frCheckEmpty => 'Pustaka: kosong';

  @override
  String get frCheckLocal => 'Hanya komputer ini yang bisa mengakses API';

  @override
  String get frCheckNetwork => 'Komputer lain bisa mengakses API dengan token';

  @override
  String get frApiSettings => 'Atur akses API';

  @override
  String get frApiSettingsTip =>
      'Atur akses API. Menutup penyiapan dan membuka API lokal di Pengaturan. Akses tetap sama.';

  @override
  String get frFinishHint => 'myPresenter mencadangkan pustaka setiap malam';

  @override
  String get scrDefaultsLive => 'Ibadah berlangsung. Perubahan langsung tersimpan.';

  @override
  String get scrDefaultsUnlock => 'Buka kunci pengaturan';

  @override
  String get scrDefaultsSave => 'Perubahan langsung tersimpan';

  @override
  String get scrStageSyncHint => 'Jika tersedia, tata letak Stage dengan nama yang sama ikut dipilih';

  @override
  String get scrPresetLive => 'Preset ini sedang tayang. Saat Anda menyimpan, layar yang memakainya langsung berubah.';

  @override
  String get scrPresetLater =>
      'Preset ini tidak sedang tayang. Perubahan yang disimpan terlihat saat preset dipakai lagi.';

  @override
  String get scrPresetUnlock => 'Buka kunci preset';

  @override
  String get scrEmpty => 'Tambahkan output untuk memilih tujuan';

  @override
  String get scrLayoutLive =>
      'Terapkan menyimpan semua perubahan. Layar yang memakai pengaturan tersebut langsung berubah.';

  @override
  String get scrLocked => 'Ibadah berlangsung. Tombol Terapkan langsung mengubah layar.';

  @override
  String get scrUnlock => 'Buka kunci output';

  @override
  String scrPending(int n) {
    return '$n perubahan belum diterapkan';
  }

  @override
  String get scrApplied => 'Diterapkan. Layar sudah menampilkan perubahannya.';

  @override
  String get scrOutputs => 'Output';

  @override
  String get scrScreen => 'Layar';

  @override
  String get scrKind => 'Jenis';

  @override
  String get scrDestination => 'Tujuan';

  @override
  String get scrFormat => 'Format';

  @override
  String get scrAlpha => 'Alpha';

  @override
  String get scrStatus => 'Status';

  @override
  String get scrTally => 'Tally dari vMix';

  @override
  String get scrDisplay => 'Layar';

  @override
  String get scrNotSent => 'Tidak dikirim';

  @override
  String scrSending(String receivers) {
    return 'Mengirim · $receivers';
  }

  @override
  String scrMonitorOn(int n) {
    return 'Monitor $n tersambung';
  }

  @override
  String get scrMonitorOff => 'Monitor tidak tersambung';

  @override
  String get scrTallyNone => 'Tidak dilaporkan';

  @override
  String get scrAlphaNone => 'Tidak ada';

  @override
  String get scrAlphaStraight => 'Straight';

  @override
  String get scrAlphaPremultiplied => 'Premultiplied';

  @override
  String get scrKey => 'Untuk switcher video';

  @override
  String get scrKeyOff => 'Mati';

  @override
  String get scrKeyBlack => 'Lirik di atas hitam';

  @override
  String get scrKeyGreen => 'Lirik di atas hijau';

  @override
  String get scrKeyHint => 'Switcher mengganti warna ini dengan gambar kamera. Latar tidak tampil di output ini.';

  @override
  String get scrKeyFill => 'Key dan fill';

  @override
  String get scrKeyFillHint =>
      'Kartu mengirim lirik lewat satu konektor SDI dan key-nya lewat konektor yang lain. Di ATEM, nyalakan “Pre Multiplied Key”. Latar tidak tampil di output ini.';

  @override
  String get scrSdiOff => 'Kartu SDI tidak tersambung';

  @override
  String scrSdiSignal(String signal) {
    return 'Sinyal SDI: $signal';
  }

  @override
  String get scrSdiMissing => 'Sambungkan kartu dan pasang Desktop Video dari Blackmagic, atau pilih tujuan lain.';

  @override
  String get scrSdiBusy => 'Program lain sedang memakai kartu ini. Tutup program itu.';

  @override
  String get scrSdiFormat =>
      'Kartu ini tidak dapat mengirim ukuran ini pada frame rate ini. Pilih ukuran atau frame rate lain.';

  @override
  String get scrSdiNoKey => 'Kartu ini hanya punya satu konektor. Pilih lirik di atas hitam atau hijau.';

  @override
  String get scrAddDisplay => 'Tambah output layar';

  @override
  String get scrAddOutput => 'Tambah output';

  @override
  String get scrPresentationScreen => 'Layar jemaat';

  @override
  String get scrOutputApplied => 'Output diperbarui';

  @override
  String get scrRestore => 'Periksa pengaturan sebelumnya. Pilih Terapkan untuk memulihkannya.';

  @override
  String get scrAssign => 'Atur tata letak di Preset tampilan';

  @override
  String get scrLocalOnly => 'Lihat pratinjau di Edit. Pilih tujuan untuk mengirim output.';

  @override
  String get scrPrimaryWarning => 'Output ini dapat menutupi jendela operator di layar utama.';

  @override
  String get scrDraft => 'Belum disimpan';

  @override
  String get scrOutputUndo => 'Urungkan memulihkan draf. Terapkan mengubah output.';

  @override
  String get scrOmtLimit => 'OMT mendukung hingga 3840 × 2160';

  @override
  String get scrWidthStep => 'Gunakan kelipatan 4';

  @override
  String get scrRole => 'Jenis output';

  @override
  String get scrReconnect => 'Sambungkan monitor atau pilih tujuan lain.';

  @override
  String get scrNameRequired => 'Masukkan nama layar';

  @override
  String get scrDuplicate => 'Nama ini sudah dipakai layar lain.';

  @override
  String get scrNoDestination => 'Pratinjau saja';

  @override
  String get scrRemoveOutput => 'Hapus output';

  @override
  String get scrAdvancedOutput => 'Pengaturan lanjutan';

  @override
  String get scrPixelWidth => 'Lebar (px)';

  @override
  String get scrPixelHeight => 'Tinggi (px)';

  @override
  String scrDimensionRange(int max) {
    return 'Masukkan nilai dari 16 sampai $max';
  }

  @override
  String get scrRemove => 'Hapus';

  @override
  String get scrName => 'Nama';

  @override
  String get scrMonitor => 'Monitor';

  @override
  String get scrSize => 'Resolusi';

  @override
  String get scrIsStage => 'Stage';

  @override
  String get scrLooks => 'Preset tampilan';

  @override
  String get scrLooksBody => 'Pilih lapisan untuk tiap output';

  @override
  String get scrSlides => 'Slide';

  @override
  String get scrBackground => 'Latar';

  @override
  String get scrMessages => 'Pesan';

  @override
  String get scrAnnouncements => 'Pengumuman';

  @override
  String get scrLiveVideo => 'Video langsung';

  @override
  String get scrThemed => 'Slide tema mengubah gaya slide di screen ini (misalnya lower third)';

  @override
  String get scrTextBehind => 'Di belakang teks lirik';

  @override
  String get scrBackdropSlide => 'Ikuti slide';

  @override
  String get scrBackdropSoften => 'Latar dilembutkan';

  @override
  String get scrEntrance => 'Animasi teks';

  @override
  String get scrEntranceNone => 'Ikuti transisi slide';

  @override
  String get scrEntranceFade => 'Memudar';

  @override
  String get scrEntranceRise => 'Naik';

  @override
  String get scrEntranceLines => 'Per baris';

  @override
  String get scrEntranceWords => 'Per kata';

  @override
  String get scrEntranceCharacters => 'Per karakter';

  @override
  String get scrEntrancePreview => 'Pratinjau animasi';

  @override
  String get scrEntranceDuration => 'Durasi (detik)';

  @override
  String get scrEntranceOrder => 'Arah';

  @override
  String get scrEntranceStart => 'Dari awal';

  @override
  String get scrEntranceCenter => 'Dari tengah';

  @override
  String get scrEntranceEnd => 'Dari akhir';

  @override
  String get scrEntranceAfter => 'Gerak lanjutan';

  @override
  String get scrEntranceStill => 'Diam';

  @override
  String get scrEntranceGrow => 'Membesar';

  @override
  String get scrEntranceShrink => 'Mengecil';

  @override
  String get scrEntranceUp => 'Ke atas';

  @override
  String get scrEntranceDown => 'Ke bawah';

  @override
  String get scrEntranceAmount => 'Intensitas';

  @override
  String get scrEntranceSubtle => 'Halus';

  @override
  String get scrEntranceStandard => 'Sedang';

  @override
  String get scrEntranceDramatic => 'Kuat';

  @override
  String get scrEntranceReset => 'Atur ulang durasi dan gerak';

  @override
  String get scrEntranceDefault => 'Jadikan bawaan semua lirik';

  @override
  String get scrEntranceInherit => 'Bawaan lirik';

  @override
  String get scrEntranceOff => 'Tanpa animasi teks';

  @override
  String get scrEntranceMore => 'Arah dan gerak';

  @override
  String get lyricsLibraryScope => 'Lirik di pustaka';

  @override
  String get lyricsSharedScope => 'Lirik untuk semua kartu';

  @override
  String get lyricSourceName => 'Judul lagu di pustaka';

  @override
  String get lyricSourceHint => 'Perubahan di sini berlaku di semua pemakaian lagu ini';

  @override
  String get lyricNotInOrder => 'Bagian ini tidak ada dalam urutan lagu';

  @override
  String get scrLookBackground => 'Latar bawaan';

  @override
  String get scrLookBackgroundHint =>
      'Tampil jika belum ada latar yang tayang. Tekan F3 untuk menghapusnya dari layar.';

  @override
  String get scrNone => 'Tidak ada';

  @override
  String get scrRename => 'Ganti nama';

  @override
  String get scrNewName => 'Nama baru';

  @override
  String get scrRenameHint => 'Slide yang memakai preset ini mengikuti nama baru';

  @override
  String get scrStageRenameHint => 'Slide, output Stage, dan pengaturan otomatis mengikuti nama baru';

  @override
  String scrNameTaken(String name) {
    return 'Nama preset “$name” sudah dipakai.';
  }

  @override
  String scrStageNameTaken(String name) {
    return 'Tata letak Stage $name sudah ada. Pilih nama lain.';
  }

  @override
  String get scrStageLayouts => 'Tata letak Stage';

  @override
  String get scrStartLayout => 'Tata letak awal';

  @override
  String get scrNoLooks => 'Tidak ada preset tampilan di pustaka ini';

  @override
  String get healthTitle => 'Kesehatan sistem';

  @override
  String get healthChecking => 'Memeriksa';

  @override
  String get healthNothing => 'Tidak ada yang perlu diperbaiki';

  @override
  String healthCount(int n) {
    return '$n masalah';
  }

  @override
  String healthApplySafe(int n) {
    return 'Terapkan perbaikan aman ($n)';
  }

  @override
  String get healthApplySafeTip => 'Perbaikan aman tidak mengubah tayangan atau siaran';

  @override
  String get healthCheckAgain => 'Periksa ulang sistem';

  @override
  String healthCheckedAt(String time) {
    return 'Diperiksa pukul $time';
  }

  @override
  String healthSetRate(String app, String rate) {
    return 'Atur $app ke $rate FPS';
  }

  @override
  String healthSwitchSource(String app) {
    return 'Ganti sumber $app';
  }

  @override
  String healthNotCheckedCount(int n) {
    return 'Tidak diperiksa ($n)';
  }

  @override
  String get healthCheckUnavailable => 'myPresenter tidak dapat membaca hasil pemeriksaan ini.';

  @override
  String get healthUndoIfAvailable => 'Jika perbaikan bisa dibatalkan, tombol Urungkan akan muncul.';

  @override
  String get healthApply => 'Terapkan perbaikan';

  @override
  String get healthSteps => 'Lihat langkah';

  @override
  String get healthFixed => 'Beres';

  @override
  String healthPreviousFinding(String title) {
    return 'Sebelum perbaikan\n“$title”';
  }

  @override
  String healthFixedFrameRate(String actual, String expected) {
    return 'Frame rate berubah dari $actual FPS menjadi $expected FPS';
  }

  @override
  String healthFixedAt(String time) {
    return 'Diterapkan pukul $time';
  }

  @override
  String get healthWaitObs => 'Disetujui. Perbaikan dimulai setelah OBS berhenti streaming dan merekam.';

  @override
  String get healthWaitVmix => 'Disetujui. Perbaikan dimulai setelah input vMix ini berhenti tayang.';

  @override
  String get healthWaitLive => 'Disetujui. Perbaikan dimulai setelah Live selesai dan tidak ada yang tayang.';

  @override
  String healthFailed(String why) {
    return 'Belum beres: $why';
  }

  @override
  String get healthRestartObs => 'Tersimpan di OBS. Berlaku setelah OBS dibuka lagi.';

  @override
  String get healthCritical => 'Kritis';

  @override
  String get healthWarning => 'Peringatan';

  @override
  String get healthSuggestion => 'Saran';

  @override
  String healthStreamAdvice(int n) {
    return '$n saran untuk streaming OBS';
  }

  @override
  String get healthStreamScope =>
      'Pengaturan ini berasal dari profil OBS tersimpan. Tampilan LED dan skor sistem tetap sama.';

  @override
  String healthProfileAudio(String actual, String expected) {
    return 'Profil OBS tersimpan $actual kHz · Audio NDI $expected kHz';
  }

  @override
  String healthProfileColor(String actual, String expected) {
    return 'Profil OBS tersimpan $actual · Streaming $expected';
  }

  @override
  String healthProfileEncoder(String actual) {
    return 'Profil OBS memakai CPU untuk streaming ($actual).';
  }

  @override
  String get healthProfileEncoderSteps =>
      'Di OBS, buka Settings > Output.\nPeriksa pilihan encoder video.\nJika NVIDIA NVENC H.264 tersedia, uji sebelum ibadah.';

  @override
  String healthNotSetUp(String app) {
    return '$app: belum diatur';
  }

  @override
  String healthNoAnswer(String app) {
    return '$app: tidak menjawab';
  }

  @override
  String healthNoReport(String why) {
    return 'Pemeriksaan gagal. $why';
  }

  @override
  String get healthNetwork => 'Jaringan';

  @override
  String healthSavedProfile(String rate) {
    return 'Profil OBS tersimpan · $rate FPS';
  }

  @override
  String healthProfileRate(String actual, String expected) {
    return 'Profil OBS tersimpan memakai $actual FPS. myPresenter mengirim $expected FPS.';
  }

  @override
  String healthProfileMaster(String actual, String expected) {
    return 'Profil OBS tersimpan $actual FPS · vMix $expected FPS';
  }

  @override
  String get healthProfileRateEffect => 'Jika memakai profil ini, teks bergerak dan video bisa tersendat.';

  @override
  String healthProfileRateSteps(String expected) {
    return 'Di OBS, buka Settings > Video.\nAtur frame rate ke $expected FPS.\nPilih OK.';
  }

  @override
  String healthKeyframe(String actual, String expected) {
    return 'Interval keyframe OBS $actual detik. YouTube menyarankan $expected detik.';
  }

  @override
  String get healthKeyframeEffect => 'Interval ini berlaku untuk streaming. Jeda di layar LED tetap sama.';

  @override
  String healthKeyframeSteps(String expected) {
    return 'Di OBS, buka Settings > Output.\nPilih Streaming.\nAtur Keyframe Interval ke $expected detik.\nPilih OK.';
  }

  @override
  String healthFrameRate(String actual, String expected) {
    return 'OBS berjalan di $actual FPS. vMix diatur ke $expected FPS.';
  }

  @override
  String get healthFrameRateEffect =>
      'OBS mengulang atau membuang frame secara berkala. Lirik dan video yang bergerak bisa tersendat di siaran.';

  @override
  String healthFrameRateFix(String expected) {
    return 'Atur OBS ke $expected FPS, sama dengan vMix';
  }

  @override
  String healthFrameRateOwn(String actual, String expected) {
    return 'myPresenter mengirim $actual FPS. vMix diatur ke $expected FPS.';
  }

  @override
  String get healthFrameRateOwnEffect =>
      'vMix mengulang atau melewati frame. Gerakan lirik di layar LED dan siaran bisa tersendat.';

  @override
  String healthFrameRateOwnFix(String expected) {
    return 'Atur output myPresenter ke $expected FPS. Perubahan langsung berlaku.';
  }

  @override
  String get healthFrameRateVmix =>
      'Frame rate vMix tidak terbaca. Samakan myPresenter dan OBS dengan Master Frame Rate di Settings > Display pada vMix.';

  @override
  String healthResolution(String subject, String actual, String expected) {
    return 'Kanvas OBS $actual. $subject mengirim $expected.';
  }

  @override
  String get healthResolutionEffect => 'OBS mengubah ukuran gambar. Lirik di siaran kurang tajam.';

  @override
  String healthResolutionSteps(String expected) {
    return 'Di OBS, buka Settings, lalu Video.\nAtur Base (Canvas) Resolution ke $expected.\nPilih OK.\nPeriksa setiap scene. Source bisa bergeser saat kanvas berubah.';
  }

  @override
  String healthResolutionVmix(String subject, String actual, String expected) {
    return '$subject mengirim $actual. vMix berjalan di $expected.';
  }

  @override
  String get healthResolutionVmixEffect => 'vMix mengubah ukuran gambar. Lirik di LED kurang tajam.';

  @override
  String healthResolutionVmixSteps(String subject, String expected) {
    return 'Di Edit, buka Output.\nPilih $subject.\nAtur Resolusi ke $expected. Jika resolusinya tidak tersedia, masukkan lebar dan tinggi di Pengaturan lanjutan.\nPilih Terapkan. Output langsung berubah.';
  }

  @override
  String healthBandwidth(String subject, String actual) {
    return 'Source OBS $subject menerima NDI dengan bandwidth $actual.';
  }

  @override
  String get healthBandwidthEffect => 'OBS mendapat gambar pratinjau yang kecil. Lirik di siaran kabur.';

  @override
  String healthBandwidthFix(String expected) {
    return 'Atur bandwidth-nya ke $expected';
  }

  @override
  String healthSourceObs(String subject, String actual) {
    return 'OBS menerima $actual di $subject. OBS tidak menerima myPresenter.';
  }

  @override
  String get healthSourceObsEffect => 'Slide myPresenter tidak sampai ke siaran.';

  @override
  String healthSourceVmix(String subject, String actual) {
    return 'vMix menerima $actual di input $subject. vMix tidak menerima myPresenter.';
  }

  @override
  String get healthSourceVmixEffect => 'Slide myPresenter tidak sampai ke LED.';

  @override
  String healthSourceFix(String expected) {
    return 'Ganti ke $expected. Lakukan ini saat myPresenter menggantikan ProPresenter.';
  }

  @override
  String healthLatency(String subject, String actual) {
    return 'Source OBS $subject memakai latency mode $actual.';
  }

  @override
  String get healthLatencyEffect => 'Dengan buffer kecil, gambar bisa tersendat saat jaringan sibuk.';

  @override
  String healthSync(String subject, String actual) {
    return 'Source OBS $subject memakai sync $actual.';
  }

  @override
  String get healthSyncEffect =>
      'Lirik bisa datang lebih awal atau terlambat dibanding gambar lain. myPresenter mengirim jam frame-nya untuk Source Timing.';

  @override
  String healthSetTo(String expected) {
    return 'Gunakan $expected';
  }

  @override
  String healthEncoder(String actual) {
    return 'OBS memakai prosesor untuk encode siaran ($actual).';
  }

  @override
  String get healthEncoderEffect => 'Prosesor bisa tertinggal. Lalu OBS melewatkan frame dan siaran tersendat.';

  @override
  String healthEncoderSteps(String expected) {
    return 'Pasang driver NVIDIA Studio $expected atau lebih baru di komputer OBS.\nNyalakan ulang komputer.\nDi OBS, buka Settings > Output.\nAtur Video Encoder ke NVIDIA NVENC H.264.\nPilih OK.';
  }

  @override
  String healthEncoderUnknown(String expected) {
    return 'Status NVENC belum diketahui. Jika Help > Log Files > View Current Log di OBS memuat “NVENC” dan “outdated_driver”, pasang driver NVIDIA versi $expected atau lebih baru.';
  }

  @override
  String healthBitrate(String actual, String expected) {
    return 'Bitrate OBS $actual Mbit/s. YouTube menyarankan $expected Mbit/s untuk ukuran gambar dan frame rate ini.';
  }

  @override
  String get healthBitrateEffect => 'Gerakan cepat dan teks kecil bisa tampak kotak-kotak di YouTube.';

  @override
  String healthBitrateFix(String expected, String upload) {
    return 'Atur video bitrate ke $expected Mbit/s. Pastikan dulu kecepatan upload $upload Mbit/s atau lebih.';
  }

  @override
  String healthBitrateSteps(String upload, String kbps) {
    return 'Pastikan kecepatan upload $upload Mbit/s atau lebih.\nDi OBS, buka Settings, lalu Output.\nAtur Bitrate ke $kbps kbps.\nPilih OK.';
  }

  @override
  String healthBitrateUnknown(String expected) {
    return 'myPresenter mengukur bitrate saat OBS menyiarkan dengan pengaturan output Advanced. YouTube menyarankan $expected Mbit/s.';
  }

  @override
  String healthKeyframeUnknown(String expected) {
    return 'OBS tidak melaporkan interval keyframe. YouTube menyarankan $expected detik, dan OBS memakai 2 detik dalam mode Simple untuk YouTube.';
  }

  @override
  String healthRateObs(String actual, String expected) {
    return 'OBS mengolah suara di $actual kHz. Suara NDI $expected kHz.';
  }

  @override
  String get healthRateObsEffect =>
      'OBS mengonversi semua suara. Ini menambah sedikit jeda dan bisa menurunkan kualitas.';

  @override
  String healthRateObsFix(String expected) {
    return 'Atur OBS ke $expected kHz. OBS memakainya setelah dibuka lagi.';
  }

  @override
  String healthRateVmix(String actual, String expected) {
    return 'vMix mengolah suara di $actual kHz. myPresenter mengirim $expected kHz.';
  }

  @override
  String get healthRateVmixEffect =>
      'vMix mengonversi suara myPresenter. Ini menambah sedikit jeda dan bisa menurunkan kualitas.';

  @override
  String healthRateVmixSteps(String hz) {
    return 'Di vMix, buka Settings.\nAtur sample rate audio ke $hz Hz.\nPilih OK.';
  }

  @override
  String healthRateOwn(String subject, String actual) {
    return '$subject memakai $actual kHz.';
  }

  @override
  String healthRateOwnEffect(String expected) {
    return 'Komputer mengonversi audio myPresenter dari $expected kHz.';
  }

  @override
  String healthRateOwnStepsMac(String subject, String hz) {
    return 'Buka Pengaturan MIDI Audio.\nPilih $subject.\nAtur Format ke $hz Hz.';
  }

  @override
  String healthRateOwnSteps(String subject, String hz) {
    return 'Buka Settings Windows, lalu System, lalu Sound.\nPilih $subject.\nAtur Format ke $hz Hz.';
  }

  @override
  String healthColourObs(String actual, String expected) {
    return 'OBS memakai warna $actual. Siaran perlu $expected.';
  }

  @override
  String healthColourSource(String subject, String actual, String expected) {
    return 'Source OBS $subject membaca NDI sebagai $actual. myPresenter mengirim $expected.';
  }

  @override
  String get healthColourEffect => 'Warna dan hitam di YouTube bisa tampak salah.';

  @override
  String healthSkipped(String actual) {
    return 'OBS melewatkan $actual% frame siaran dalam satu menit terakhir.';
  }

  @override
  String get healthSkippedEffect => 'Siaran tersendat.';

  @override
  String get healthSkippedSteps =>
      'Periksa penggunaan CPU di OBS.\nJika tinggi, gunakan encoder NVIDIA.\nAnda juga bisa memilih Encoder Preset yang lebih cepat atau menurunkan bitrate.';

  @override
  String healthCongestion(String actual) {
    return 'Upload terlalu lambat untuk siaran. Congestion $actual%.';
  }

  @override
  String get healthCongestionEffect => 'OBS membuang frame. Penonton melihat siaran tersendat.';

  @override
  String get healthCongestionSteps =>
      'Hentikan upload lain di jaringan gereja.\nSambungkan komputer OBS dengan kabel, bukan Wi-Fi.\nJika masih terjadi, atur bitrate yang lebih rendah.';

  @override
  String get healthBooth => 'Kinerja komputer';

  @override
  String get healthDetails => 'Detail teknis';

  @override
  String get healthDetailsTip =>
      'Detail teknis. Menampilkan koneksi, beban komputer, dan hal yang belum bisa diperiksa. Pilih lagi untuk menutupnya.';

  @override
  String healthLinkDetail(String subject, String actual) {
    return '$subject: $actual Mbit/s. NDI perlu sekitar 125 Mbit/s untuk setiap layar 1080p.';
  }

  @override
  String healthAlphaDetail(String subject) {
    return '$subject: alpha mati. vMix dan OBS memakai alpha untuk key teks.';
  }

  @override
  String get healthDisplays => 'Monitor';

  @override
  String get healthDisplayLimit => 'Komputer melaporkan status sambungan. Periksa gambar di setiap layar.';

  @override
  String get healthDisplayFailed => 'Output tidak tersedia';

  @override
  String healthDisplayMissing(String screen) {
    return 'Monitor untuk $screen tidak tersambung';
  }

  @override
  String healthDisplayWindow(String screen) {
    return 'Output untuk $screen gagal dibuka';
  }

  @override
  String get healthDisplayEffect => 'Gambar myPresenter belum sampai ke monitor ini. Tujuan layar tetap sama.';

  @override
  String get healthDisplaySteps =>
      'Nyalakan proyektor atau monitor.\nPeriksa kabel dan input.\nTunggu sampai komputer mendeteksi monitor.\nPeriksa gambar di layar tujuan.';

  @override
  String get healthDisplayWindowSteps =>
      'Periksa pengaturan layar di komputer ini.\nSetelah ibadah selesai, buka ulang myPresenter.\nPeriksa gambar di layar tujuan.';

  @override
  String healthSdi(String screen) {
    return 'Tidak ada gambar SDI untuk $screen';
  }

  @override
  String get healthSdiEffect => 'Switcher video tidak menerima gambar dari output ini. Tujuan output tetap sama.';

  @override
  String get healthSdiCardSteps =>
      'Periksa kabel kartu SDI.\nPasang Desktop Video dari Blackmagic, lalu nyalakan ulang komputer.\nPeriksa gambar di switcher.';

  @override
  String get healthSdiBusySteps =>
      'Tutup program yang memakai kartu ini, misalnya OBS atau Media Express.\nPeriksa gambar di switcher.';

  @override
  String get healthSdiFormatSteps =>
      'Buka Output dan pilih output ini.\nPilih ukuran dan frame rate yang didukung kartu.\nPilih Terapkan.\nPeriksa gambar di switcher.';

  @override
  String get healthSdiKeySteps =>
      'Buka Output dan pilih output ini.\nDi “Untuk switcher video”, pilih lirik di atas hitam atau hijau.\nPilih Terapkan.\nPeriksa gambar di switcher.';

  @override
  String get healthGraphics => 'Grafis';

  @override
  String get healthProcessor => 'Render dengan CPU';

  @override
  String get healthGpuReady => 'Dekode video perangkat keras tersedia';

  @override
  String get healthGpuInactive => 'Dekode video perangkat keras tidak aktif';

  @override
  String healthGraphicsCache(String size) {
    return 'Cache gambar dan lapisan · $size MiB';
  }

  @override
  String get healthFrameTime => 'Waktu per frame';

  @override
  String healthFrameP99(String work, String budget) {
    return '99% frame dalam $work ms · target $budget ms';
  }

  @override
  String healthFrameCount(String frames, String missed) {
    return '$frames diproses · $missed terlewat';
  }

  @override
  String get healthFrameTip => 'Waktu di myPresenter, belum termasuk mixer dan layar';

  @override
  String get healthProfileSource => 'Profil OBS tersimpan';

  @override
  String get healthRates => 'Frame rate';

  @override
  String healthAppRate(String app, String rate) {
    return '$app $rate FPS';
  }

  @override
  String healthSavedRates(String rates) {
    return 'Dari pengaturan · $rates';
  }

  @override
  String healthInputRate(String actual, String expected) {
    return 'OBS memakai $actual FPS untuk gambar myPresenter yang masuk pada $expected FPS.';
  }

  @override
  String get healthInputEffect => 'Gerakan lirik dan video di OBS bisa tersendat.';

  @override
  String get healthInputSteps =>
      'Sebelum acara, periksa frame rate layar di myPresenter.\nDi OBS, buka Settings > Video.\nJika kedua aplikasi memakai jalur gambar yang sama, samakan frame rate sebelum latihan.';

  @override
  String healthFramePeak(String peak) {
    return 'Frame terlama $peak ms';
  }

  @override
  String healthFrameReadback(String peak, String copy) {
    return 'Frame terlama $peak ms, termasuk $copy ms untuk mengambil gambar dari GPU.';
  }

  @override
  String get healthRenderTitle => 'Render OBS';

  @override
  String healthRenderCount(String missed, String total, String seconds) {
    return '$missed dari $total frame terlewat dalam $seconds detik';
  }

  @override
  String healthRenderLag(String actual) {
    return 'OBS terlambat merender $actual% frame.';
  }

  @override
  String get healthRenderEffect => 'Gambar di LED bisa tersendat meskipun streaming mati.';

  @override
  String get healthRenderSteps =>
      'Di OBS, buka View > Stats.\nPeriksa Frames missed due to rendering lag.\nSaat latihan, kurangi sumber video aktif satu per satu.\nPeriksa lagi gambar di layar tujuan.';

  @override
  String get healthDecoding => 'Video aktif';

  @override
  String healthDecodeCounts(String fast, String cpu) {
    return 'GPU × $fast  ·  CPU × $cpu';
  }

  @override
  String get healthDecodeNone => 'Tidak ada video yang diputar';

  @override
  String healthDecodeError(String count) {
    return 'Gagal diputar · $count';
  }

  @override
  String get healthDevice => 'Audio lokal';

  @override
  String get healthDeviceActive => 'Perangkat audio aktif';

  @override
  String get healthDeviceOff => 'Keluaran dimatikan';

  @override
  String get healthDeviceOpening => 'Menyambungkan…';

  @override
  String get healthDeviceMissing => 'Perangkat audio tidak tersedia';

  @override
  String healthRestored(String when) {
    return 'Pustaka dipulihkan dari cadangan $when';
  }

  @override
  String get healthRestoredEffect => 'File pustaka rusak. Perubahan setelah waktu itu tidak ikut.';

  @override
  String get healthRestoredSteps => 'Periksa rundown untuk ibadah ini.\nPeriksa drive komputer operator.';

  @override
  String get healthNoBackup => 'Pustaka belum dicadangkan';

  @override
  String get healthNoBackupEffect => 'Folder cadangan tidak bisa ditulis saat aplikasi dibuka.';

  @override
  String get healthNoBackupSteps =>
      'Sambungkan drive cadangan ke komputer booth.\nDi Pengaturan > Impor dan cadangan, periksa folder cadangan.\nBuka ulang myPresenter di komputer booth.';

  @override
  String get healthBackupFolder => 'Pengaturan folder cadangan';

  @override
  String get healthBackupFolderTip =>
      'Pengaturan folder cadangan. Menampilkan folder tempat menyimpan cadangan. File tidak berubah.';

  @override
  String get healthBackupSync => 'Pengaturan cadangan cloud';

  @override
  String get healthBackupSyncTip =>
      'Pengaturan cadangan cloud. Menampilkan status dan pengaturan cadangan cloud. File tidak berubah.';

  @override
  String get healthBackupBooth => 'Di komputer booth, buka Pengaturan > Impor dan cadangan.';

  @override
  String get healthFirewall => 'Windows Firewall dapat memblokir koneksi ke myPresenter';

  @override
  String get healthFirewallEffect =>
      'Penerima di komputer lain, seperti vMix dan OBS, mungkin tidak bisa tersambung. Laptop pembicara tersambung lewat internet, bukan lewat jaringan ini, dengan jeda sedikit lebih lama.';

  @override
  String get healthFirewallFix =>
      'Tambahkan aturan Windows Firewall untuk jaringan pribadi. Windows meminta izin admin.';

  @override
  String get healthRenderer => 'Layar dirender dengan CPU';

  @override
  String get healthRendererEffect => 'Gambar bisa tersendat saat video diputar.';

  @override
  String get healthRendererSteps =>
      'Periksa driver grafis komputer operator.\nSebelum ibadah, jalankan ulang myPresenter dengan GPU khusus.';

  @override
  String get healthSlowFrames => 'Komputer terlambat memproses frame';

  @override
  String healthSlowEffect(String actual, String expected) {
    return '99% frame memerlukan hingga $actual ms dengan target $expected ms. Video bisa tersendat.';
  }

  @override
  String get healthSlowSteps =>
      'Tutup aplikasi yang tidak digunakan di komputer operator.\nPeriksa kembali setelah 10 detik.';

  @override
  String get healthDeviceEffect =>
      'Suara tidak bisa keluar dari perangkat pilihan. Audio di layar jaringan memakai jalur terpisah.';

  @override
  String get healthDeviceSteps =>
      'Periksa kabel dan perangkat audio.\nDi Pengaturan, periksa keluaran audio.\nSebelum ibadah, putar suara uji.';

  @override
  String get healthUnheard => 'Ada suara, tetapi perangkat output belum dipilih';

  @override
  String get healthUnheardEffect => 'Suara tidak terdengar dari komputer booth.';

  @override
  String get healthUnheardSteps =>
      'Di komputer booth, buka Pengaturan, lalu Audio.\nPilih perangkat output.\nPutar suara uji.';

  @override
  String get audioSettings => 'Pengaturan audio';

  @override
  String get audioSettingsTip =>
      'Pengaturan audio. Membuka Pengaturan di halaman Audio. Layar dan suara tidak berubah.';

  @override
  String get healthDecodeEffect => 'Gambar bisa berhenti atau hilang.';

  @override
  String get healthDecodeSteps =>
      'Periksa video yang sedang tayang beserta latarnya.\nCoba salinan file di komputer operator.\nGanti file jika tetap gagal.';

  @override
  String get healthRenderStalled => 'Data render terhenti selama 5 detik';

  @override
  String get healthRenderStalledEffect =>
      'Tampilan layar bisa berhenti. Hasil pengukuran sebelumnya sudah kedaluwarsa.';

  @override
  String get healthRenderStalledSteps =>
      'Periksa layar fisik.\nPeriksa komputer operator.\nPeriksa kembali saat gambar sudah bergerak.';

  @override
  String healthNoReceiver(String subject, String expected) {
    return 'Tidak ada yang menerima $subject. $expected memakainya.';
  }

  @override
  String healthNoReceiverEffect(String expected) {
    return '$expected tidak menampilkan apa pun dari myPresenter.';
  }

  @override
  String get healthNoReceiverSteps =>
      'Di vMix atau OBS, pilih lagi sumber NDI.\nPastikan kedua komputer ada di jaringan yang sama.\nPastikan firewall di kedua komputer mengizinkan NDI.';

  @override
  String healthAlpha(String subject) {
    return 'Lirik tanpa latar di $subject tampil di atas kotak hitam.';
  }

  @override
  String healthAlphaEffect(String subject, String expected) {
    return 'Preset $expected tidak memakai latar, tetapi $subject tidak mengirim latar transparan.';
  }

  @override
  String healthAlphaFix(String subject) {
    return 'Kirim latar transparan di $subject';
  }

  @override
  String healthLink(String actual) {
    return 'Jaringan komputer ini lambat ($actual Mbit/s).';
  }

  @override
  String get healthLinkEffect => 'Gambar di vMix atau OBS bisa berhenti atau tersendat.';

  @override
  String get healthLinkStepsMac =>
      'Hubungkan kabel Cat 6 ke port switch gigabit.\nBuka Pengaturan Sistem > Jaringan > Ethernet.\nPilih Detail, lalu Perangkat Keras.\nPeriksa kecepatan koneksi.';

  @override
  String get healthLinkSteps =>
      'Hubungkan kabel Cat 6 ke port switch gigabit.\nDi Windows, buka Settings > Network & internet > Ethernet.\nPeriksa kecepatan koneksi.';

  @override
  String get healthObsDown => 'myPresenter tidak bisa menghubungi OBS.';

  @override
  String healthObsDownEffect(String actual) {
    return 'OBS tidak diperiksa, jadi masalah di siaran tidak terlihat. Penyebab: $actual';
  }

  @override
  String get healthObsDownSteps =>
      'Buka OBS di komputer siaran.\nBuka Tools > WebSocket Server Settings.\nPilih Enable WebSocket server.\nPeriksa nomor port.\nJika perlu, minta admin menyimpan kata sandi OBS di komputer ini.';

  @override
  String get healthVmixDown => 'myPresenter tidak bisa menghubungi vMix.';

  @override
  String healthVmixDownEffect(String actual) {
    return 'vMix tidak diperiksa. Penyebab: $actual';
  }

  @override
  String get healthVmixDownSteps =>
      'Buka vMix.\nDi vMix, buka Settings, lalu Web Controller.\nNyalakan Web Controller. Pakai port 8088.\nPilih OK.';

  @override
  String get restartToUpdate => 'Mulai ulang untuk memperbarui';

  @override
  String updateReady(String version) {
    return 'myPresenter $version siap. Semua output berhenti saat aplikasi dimulai ulang.';
  }

  @override
  String get closeTitle => 'Tutup myPresenter?';

  @override
  String closeBody(String screens) {
    return 'Output berhenti: $screens. vMix dan penerima lain menampilkan hitam.';
  }

  @override
  String get keepRunning => 'Tetap jalankan';

  @override
  String get closeAndStop => 'Tutup dan hentikan output';

  @override
  String get setCheckUpdates => 'Periksa pembaruan';

  @override
  String get olderBooth => 'Booth versi lama';

  @override
  String get olderBoothHint =>
      'Timer Live dan Akhiri Live memerlukan myPresenter 0.4.6 atau lebih baru. Di komputer booth, buka Pengaturan → Pembaruan.';

  @override
  String get closeLiveBody =>
      'Menutup myPresenter akan mengakhiri Live dan menghentikan semua output. Progres rundown tetap tersimpan.';

  @override
  String get closeLiveNow => 'Akhiri Live dan tutup';

  @override
  String get restartLiveBody =>
      'Memulai ulang akan mengakhiri Live dan menghentikan semua output. Progres rundown tetap tersimpan.';

  @override
  String updateDownloading(int percent) {
    return 'Mengunduh $percent%';
  }

  @override
  String get updateVerifying => 'Memverifikasi pembaruan…';

  @override
  String get updateCheckFailed => 'Gagal memeriksa pembaruan';

  @override
  String get setChecking => 'Memeriksa pembaruan…';

  @override
  String get setUpToDate => 'myPresenter sudah versi terbaru';

  @override
  String get restartTitle => 'Mulai ulang untuk memperbarui?';

  @override
  String get updateChanged => 'Mulai ulang batal. Periksa Live.';

  @override
  String get installingUpdate => 'Memasang pembaruan…';

  @override
  String get restartBody =>
      'Semua output berhenti saat aplikasi dimulai ulang. Pilih aba-aba berikutnya setelah myPresenter terbuka kembali.';

  @override
  String get restartNow => 'Mulai ulang sekarang';

  @override
  String get scrFrameRate => 'Frame rate semua output';

  @override
  String get scrFrameRateHint => 'Samakan dengan mixer video. Waktu pemutaran video yang sedang tayang tetap sama.';

  @override
  String get scrRenameNdi => 'Setelah mengganti nama, pilih sumber NDI baru di vMix atau OBS';

  @override
  String scrNdiSource(String name) {
    return 'Sumber NDI: $name';
  }

  @override
  String get scrChangeNote => 'Terapkan perubahan hanya pada output yang diedit';

  @override
  String get setImport => 'Impor';

  @override
  String setImportTitle(int n) {
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String nString = nNumberFormat.format(n);

    return 'Ganti pustaka dengan $nString presentasi dari ProPresenter?';
  }

  @override
  String setRestoreTitle(String date) {
    return 'Ganti pustaka dengan cadangan $date?';
  }

  @override
  String get setImportBody =>
      'myPresenter mencadangkan pustaka saat ini terlebih dahulu. Slide yang sedang tayang tetap tampil.';

  @override
  String get setImporting => 'Mengimpor dari ProPresenter. Pustaka besar perlu sekitar satu menit.';

  @override
  String setImported(int n) {
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String nString = nNumberFormat.format(n);

    return '$nString presentasi diimpor. Pustaka sebelumnya disimpan sebagai cadangan.';
  }

  @override
  String get setBackupList => 'Cadangan tersimpan';

  @override
  String get setBackupNone => 'Belum ada cadangan di folder ini';

  @override
  String get setRestore => 'Pulihkan pustaka';

  @override
  String get setLibraryUnconfirmed => 'Booth belum mengonfirmasi perubahan. Periksa pustaka sebelum mencoba lagi.';

  @override
  String setRestored(int n) {
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String nString = nNumberFormat.format(n);

    return 'Dipulihkan: $nString presentasi. Pustaka sebelumnya disimpan sebagai cadangan.';
  }

  @override
  String edArchived(int n) {
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String nString = nNumberFormat.format(n);

    return 'Diarsipkan ($nString)';
  }

  @override
  String get edLook => 'Preset';

  @override
  String get edStageLayout => 'Tata letak Stage';

  @override
  String get edUnlocked => 'Kunci terbuka. Pilih Terapkan untuk memperbarui layar.';

  @override
  String get edLockAgain => 'Kunci lagi';

  @override
  String get edNoPending => 'Tidak ada perubahan yang menunggu';

  @override
  String edAppliedOnAir(String names) {
    return '$names diterapkan. Layar sudah menampilkannya.';
  }

  @override
  String edAppliedLater(String names) {
    return '$names diterapkan. Tampil saat slide berikutnya memakainya.';
  }

  @override
  String edApplyUndone(String names) {
    return '$names dipulihkan';
  }

  @override
  String get edEditUndone => 'Perubahan diurungkan';

  @override
  String get edDiscarded => 'Perubahan dibatalkan';

  @override
  String get edWaits => 'Pilih Terapkan untuk memperbarui output';

  @override
  String edUsedBy(int n, int p) {
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String nString = nNumberFormat.format(n);
    final intl.NumberFormat pNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String pString = pNumberFormat.format(p);

    return 'Dipakai $nString slide di $pString presentasi';
  }

  @override
  String edOwn(int n, String name) {
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String nString = nNumberFormat.format(n);

    return 'Preset “$name” dipilih langsung di $nString slide.';
  }

  @override
  String edAuto(int n, String kind) {
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String nString = nNumberFormat.format(n);

    return '$nString slide memakai preset bawaan untuk $kind.';
  }

  @override
  String get edArchivedNote => 'Belum ada slide di pustaka yang memakai preset ini.';

  @override
  String get edOnAirApply => 'Terapkan langsung mengubah tayangan. Urungkan memulihkan pengaturan sebelumnya.';

  @override
  String edNotOnAir(String name) {
    return 'Setelah Anda memilih Terapkan, perubahan terlihat saat slide memakai $name lagi.';
  }

  @override
  String get edAudience => 'Layar jemaat';

  @override
  String edKeyedOver(String top, String below) {
    return '$top ditumpuk di atas $below';
  }

  @override
  String edOver(String top, String below) {
    return '$top di atas $below';
  }

  @override
  String get edLowerThird => 'Lower third';

  @override
  String get edLowerThirdSub => 'Ditumpuk di atas kamera';

  @override
  String get edStageGroup => 'Stage';

  @override
  String get edKeyed => 'ditumpuk';

  @override
  String get edText => 'Teks';

  @override
  String get edAsDesigned => 'Pakai gaya slide';

  @override
  String get edOneStyle => 'Pakai gaya preset';

  @override
  String edStylesToday(int n, int s, int p) {
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String nString = nNumberFormat.format(n);
    final intl.NumberFormat sNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String sString = sNumberFormat.format(s);
    final intl.NumberFormat pNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String pString = pNumberFormat.format(p);

    return '$nString slide di pustaka memakai $sString gaya teks di $pString posisi';
  }

  @override
  String get edRestyled => 'Mengikuti gaya preset';

  @override
  String get edNoSlides => 'Tidak ada slide di layar ini';

  @override
  String edStagePair(String name, String kind) {
    return 'Tata letak Stage $name untuk $kind';
  }

  @override
  String get edStageNone => 'Tata letak Stage mengikuti jenis slide';

  @override
  String get edEditStage => 'Ubah tata letak Stage';

  @override
  String edKeepsOwn(String name) {
    return 'Tata letak Stage · $name';
  }

  @override
  String get edPreview => 'Pratinjau';

  @override
  String get edPreviewOnly => 'Pilih Terapkan untuk memperbarui layar';

  @override
  String get edNow => 'Tersimpan';

  @override
  String get edWithChanges => 'Draf';

  @override
  String get edSafe => 'Area aman';

  @override
  String get edMask => 'Masker LED';

  @override
  String get edOff => 'Mati';

  @override
  String get edSample => 'Contoh';

  @override
  String get edTypical => 'Dari pustaka';

  @override
  String get edLongest => 'Baris terpanjang';

  @override
  String get edMost => 'Baris terbanyak';

  @override
  String edSlideOf(int i, int n) {
    final intl.NumberFormat iNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String iString = iNumberFormat.format(i);
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String nString = nNumberFormat.format(n);

    return 'slide $iString dari $nString';
  }

  @override
  String edChars(int n) {
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String nString = nNumberFormat.format(n);

    return '$nString karakter dalam satu baris';
  }

  @override
  String edLinesN(int n) {
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String nString = nNumberFormat.format(n);

    return '$nString baris';
  }

  @override
  String get edPrevSample => 'Contoh sebelumnya';

  @override
  String get edNextSample => 'Contoh berikutnya';

  @override
  String edStyleOn(String screen) {
    return 'Gaya di $screen';
  }

  @override
  String get edElText => 'Teks';

  @override
  String get edElRef => 'Referensi';

  @override
  String get edElVerse => 'Ayat';

  @override
  String get edElBand => 'Gambar pita';

  @override
  String get edFont => 'Font';

  @override
  String get edEnterNumber => 'Masukkan angka';

  @override
  String get edSize => 'Ukuran';

  @override
  String get edCaps => 'Huruf kapital';

  @override
  String get edColour => 'Warna';

  @override
  String get edOutline => 'Garis tepi';

  @override
  String get edBand => 'Pita';

  @override
  String get edBandNone => 'Tidak ada';

  @override
  String get edBandSoft => 'Lembut';

  @override
  String get edBandSolid => 'Padat';

  @override
  String get edOpacity => 'Kepekatan';

  @override
  String get edPosition => 'Posisi';

  @override
  String get edLyricPosition => 'Posisi lirik';

  @override
  String get edUsePresetStyle => 'Pakai gaya teks preset';

  @override
  String get edLyricsHidden => 'Lirik disembunyikan di layar ini';

  @override
  String get edCustomPosition => 'Posisi khusus';

  @override
  String get edDragLyrics => 'Geser kotak lirik di pratinjau';

  @override
  String get edPLower => 'Sepertiga bawah';

  @override
  String get edPCentre => 'Tengah';

  @override
  String get edPTop => 'Atas';

  @override
  String edLinesFit(int n) {
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String nString = nNumberFormat.format(n);

    return 'Muat $nString baris';
  }

  @override
  String get edReplace => 'Ganti…';

  @override
  String get edRemove => 'Hapus';

  @override
  String get edFile => 'File';

  @override
  String edCut(int n, int total, String look) {
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String nString = nNumberFormat.format(n);
    final intl.NumberFormat totalNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return 'Teks melewati kotak pada $nString dari $totalString slide $look.';
  }

  @override
  String edWraps(int n) {
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String nString = nNumberFormat.format(n);

    return 'Teks turun ke baris berikutnya pada $nString slide lain.';
  }

  @override
  String edAllFit(String look) {
    return 'Semua slide $look muat';
  }

  @override
  String get edFitNote => 'Diukur dengan font di komputer ini';

  @override
  String get edNotInstalled => 'Font tidak tersedia. Teks memakai font pengganti.';

  @override
  String edMissingTag(String font) {
    return '$font (tidak ada)';
  }

  @override
  String edStageUse(String kind, int n) {
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String nString = nNumberFormat.format(n);

    return 'Tata letak Stage otomatis untuk $kind ($nString slide)';
  }

  @override
  String edStageUnsent(String screen) {
    return '$screen belum memiliki tujuan.';
  }

  @override
  String get edStageNoUse => 'Tidak ada output Stage yang otomatis memakai tata letak ini';

  @override
  String get edOnStageApply => 'Terapkan langsung mengubah Stage. Urungkan memulihkan tata letak sebelumnya.';

  @override
  String get edStageNotOn =>
      'Setelah Anda memilih Terapkan, perubahan terlihat saat Stage memakai tata letak ini lagi.';

  @override
  String edStageSaved(String names) {
    return '$names tersimpan. Perubahan terlihat saat Stage memakai tata letak ini lagi.';
  }

  @override
  String get edSeenOn => 'Dilihat di';

  @override
  String edSeenScreen(String name, int w, int h) {
    final intl.NumberFormat wNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String wString = wNumberFormat.format(w);
    final intl.NumberFormat hNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String hString = hNumberFormat.format(h);

    return '$name · $wString × $hString';
  }

  @override
  String edSeenLayout(int w, int h) {
    final intl.NumberFormat wNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String wString = wNumberFormat.format(w);
    final intl.NumberFormat hNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String hString = hNumberFormat.format(h);

    return 'Layout · $wString × $hString';
  }

  @override
  String edStretch(String name, int x, int y, int t) {
    final intl.NumberFormat xNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String xString = xNumberFormat.format(x);
    final intl.NumberFormat yNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String yString = yNumberFormat.format(y);
    final intl.NumberFormat tNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String tString = tNumberFormat.format(t);

    return 'Di $name, lebar kotak menjadi $xString% dan tingginya $yString%. Ukuran teks menjadi $tString%.';
  }

  @override
  String edAsShown(String name, int w, int h) {
    final intl.NumberFormat wNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String wString = wNumberFormat.format(w);
    final intl.NumberFormat hNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String hString = hNumberFormat.format(h);

    return 'Ditempatkan seperti tampil di $name: $wString × $hString';
  }

  @override
  String edDeleted(String name) {
    return '$name dihapus';
  }

  @override
  String get edAdd => 'Tambah';

  @override
  String get edACur => 'Teks slide ini';

  @override
  String get edANext => 'Teks slide berikutnya';

  @override
  String get edACurPic => 'Gambar slide ini';

  @override
  String get edANextPic => 'Gambar slide berikutnya';

  @override
  String edATimer(String name) {
    return 'Timer: $name';
  }

  @override
  String get edAClock => 'Jam';

  @override
  String get edAMsg => 'Pesan Stage';

  @override
  String edAOut(String name) {
    return 'Output: $name';
  }

  @override
  String get edALabel => 'Label';

  @override
  String edALabelText(String text) {
    return 'Label: $text';
  }

  @override
  String edAOther(String name) {
    return 'Tidak ditampilkan: $name';
  }

  @override
  String get edAlL => 'Rata kiri';

  @override
  String get edAlC => 'Tengahkan horizontal';

  @override
  String get edAlR => 'Rata kanan';

  @override
  String get edAlT => 'Rata atas';

  @override
  String get edAlM => 'Tengahkan vertikal';

  @override
  String get edAlB => 'Rata bawah';

  @override
  String get alignElement => 'Ratakan elemen';

  @override
  String get alignElementMenuTip =>
      'Ratakan elemen. Menampilkan pilihan posisi di dalam area aman slide. Tekan Esc untuk menutup menu tanpa memindahkan elemen.';

  @override
  String get alignStageElementMenuTip =>
      'Ratakan elemen. Menampilkan pilihan posisi di seluruh layar Stage. Tekan Esc untuk menutup menu tanpa memindahkan elemen.';

  @override
  String alignElementTip(String name) {
    return '$name. Memindahkan elemen terpilih ke posisi ini. Ctrl+Z mengembalikannya ke posisi semula.';
  }

  @override
  String get edFwd => 'Bawa ke depan';

  @override
  String get edBack => 'Kirim ke belakang';

  @override
  String get edDel => 'Hapus';

  @override
  String get edElements => 'Elemen';

  @override
  String get edFrontFirst => 'Paling depan di atas';

  @override
  String get edShows => 'Menampilkan';

  @override
  String get edFit => 'Ukuran teks';

  @override
  String get edFitGrow => 'Kecilkan dan besarkan agar pas';

  @override
  String get edFitShrink => 'Kecilkan agar pas';

  @override
  String get edFitFixed => 'Ukuran tetap';

  @override
  String edOnProjector(String name, int n) {
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String nString = nNumberFormat.format(n);

    return 'Di $name: $nString px';
  }

  @override
  String get edSampleMsg => 'Contoh pesan';

  @override
  String edFallback(String name) {
    return 'Output dari tata letak impor tidak tersedia. Menampilkan $name.';
  }

  @override
  String get edLabelText => 'Teks label';

  @override
  String get edAlign => 'Perataan';

  @override
  String get edValign => 'Vertikal';

  @override
  String get edSavedAsYouGo => 'Perubahan slide tersimpan otomatis di semua kartu yang memakai materi ini';

  @override
  String edSlideN(int i, int n) {
    final intl.NumberFormat iNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String iString = iNumberFormat.format(i);
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String nString = nNumberFormat.format(n);

    return 'Slide $iString dari $nString';
  }

  @override
  String get edAddText => 'Teks';

  @override
  String get edAddPic => 'Gambar';

  @override
  String get edNewText => 'Teks baru';

  @override
  String get edOnAirSlide =>
      'Layar berubah tiap kali Anda menyelesaikan kata, melepas kotak, atau 1 detik setelah penekanan tombol panah terakhir.';

  @override
  String edChosenHere(String name) {
    return '$name, dipilih di slide ini';
  }

  @override
  String edUseAuto(String name) {
    return 'Pakai preset bawaan “$name”';
  }

  @override
  String edAutoNow(String name) {
    return 'Otomatis · $name';
  }

  @override
  String edOnScreens(String name) {
    return 'Pratinjau preset “$name”';
  }

  @override
  String edThemedOn(String screen, String name) {
    return 'Ubah $name untuk mengganti gaya teks di $screen pada semua slide terkait';
  }

  @override
  String edSameBox(int n, String p) {
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String nString = nNumberFormat.format(n);

    return '$nString slide lain di $p punya kotak teks yang sama.';
  }

  @override
  String get edSameChange => 'Terapkan ke slide serupa';

  @override
  String edSameDone(int n) {
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String nString = nNumberFormat.format(n);

    return 'Diubah juga di $nString slide lain';
  }

  @override
  String edSafeWarn(int px) {
    final intl.NumberFormat pxNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String pxString = pxNumberFormat.format(px);

    return 'Teks melewati batas aman sejauh $pxString px. Sebagian layar dapat memotongnya.';
  }

  @override
  String edMaskWarn(String mask) {
    return 'Sebagian teks ini ada di area yang digelapkan $mask di LED.';
  }

  @override
  String get edTextBox => 'Kotak teks';

  @override
  String get edPicture => 'Gambar';

  @override
  String get edEnterEdit => 'Enter untuk mengetik, Esc untuk selesai';

  @override
  String get edKeysCanvas =>
      'Panah menggeser kotak yang dipilih, Shift untuk 10 px, Ctrl untuk mengubah ukuran. Alt saat menyeret: tanpa magnet. F1–F6 tetap mengosongkan layar.';

  @override
  String get edTyping => 'Mengetik di kotak teks. Esc mengembalikan tombol ke kanvas.';

  @override
  String get edNothingSel => 'Pilih elemen di kanvas atau di daftar';

  @override
  String edCanvasLabel(int w, int h) {
    final intl.NumberFormat wNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String wString = wNumberFormat.format(w);
    final intl.NumberFormat hNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String hString = hNumberFormat.format(h);

    return 'Kanvas, $wString kali $hString. Tekan Tab untuk memilih elemen berikutnya. Gunakan tombol panah untuk menggesernya.';
  }

  @override
  String get edNoPicture => 'File gambar tidak ditemukan';

  @override
  String get edChoosePicture => 'Path file gambar';

  @override
  String get edLeft => 'Kiri';

  @override
  String get edCentre => 'Tengah';

  @override
  String get edRight => 'Kanan';

  @override
  String get edTop => 'Atas';

  @override
  String get edMiddle => 'Tengah';

  @override
  String get edBottom => 'Bawah';

  @override
  String get modeLive => 'Live';

  @override
  String get modeEdit => 'Edit';

  @override
  String get modeTabs => 'Live atau Edit';

  @override
  String get modeLiveTip => 'Tampilkan kartu atau kosongkan layar';

  @override
  String get modeEditTip => 'Atur rundown, lirik, media, dan layar';

  @override
  String get searchTip => 'Cari materi, menu, dan perintah';

  @override
  String get keysTypeShort => 'Mengetik\nEsc keluar';

  @override
  String get editSavedLine => 'Tersimpan. Perubahan terlihat di Live.';

  @override
  String get rundown => 'Rundown';

  @override
  String get noRundown => 'Belum ada rundown';

  @override
  String get rundownPickTip => 'Pilih rundown tanpa menayangkannya';

  @override
  String get serviceMap => 'Peta ibadah';

  @override
  String get segmentOnAir => 'Segmen berjalan';

  @override
  String get segmentLastKnown => 'Segmen terakhir terkonfirmasi';

  @override
  String segmentNext(String name) {
    return 'Segmen berikut · $name';
  }

  @override
  String get segmentUntitled => 'Kartu';

  @override
  String segmentTip(String name) {
    return 'Lihat $name di rundown tanpa menayangkannya';
  }

  @override
  String get segmentDone => 'Selesai';

  @override
  String get segmentNow => 'sekarang';

  @override
  String get segmentAhead => 'belum';

  @override
  String get itemDone => 'selesai';

  @override
  String stripLeft(String value) {
    return 'Sisa $value menit';
  }

  @override
  String stripOver(String value) {
    return 'Lewat $value menit';
  }

  @override
  String stripStart(String time) {
    return 'Mulai sekitar $time';
  }

  @override
  String stripSpent(String value) {
    return 'Berlangsung $value menit';
  }

  @override
  String get runSheet => 'Waktu ibadah';

  @override
  String get runSchedule => 'Atur durasi kartu';

  @override
  String get runCardTimes => 'Durasi rencana per kartu';

  @override
  String get runTimingTip =>
      'Isi 5 untuk 5 menit atau 2:30 untuk 2 menit 30 detik. Durasi ini hanya untuk perkiraan selesai di Live.';

  @override
  String get runDurationError => 'Isi 0 sampai 1440 menit atau durasi seperti 2:30.';

  @override
  String runElapsed(String value) {
    return 'Berjalan $value';
  }

  @override
  String runBudget(String elapsed, String planned) {
    return '$elapsed dari $planned';
  }

  @override
  String runPlanned(String time) {
    return 'Rencana · $time';
  }

  @override
  String runFinishShort(String time) {
    return 'Selesai sekitar $time';
  }

  @override
  String runFinish(String time) {
    return 'Perkiraan selesai $time';
  }

  @override
  String runDeadline(String time) {
    return 'Target $time';
  }

  @override
  String runLate(String value) {
    return 'Terlambat $value';
  }

  @override
  String runEarly(String value) {
    return 'Lebih awal $value';
  }

  @override
  String get runOnTime => 'Sesuai jadwal';

  @override
  String runAfter(int n) {
    String _temp0 = intl.Intl.pluralLogic(n, locale: localeName, other: 'Sisa $n segmen', zero: 'Segmen terakhir');
    return '$_temp0';
  }

  @override
  String runMissing(int n) {
    return '$n kartu belum punya durasi untuk perkiraan selesai.';
  }

  @override
  String runMissingShort(int n) {
    return '$n belum diisi';
  }

  @override
  String get runEstimateOnly => 'Hanya perkiraan waktu kartu ini yang berubah. Pemutaran dan timer tetap sama.';

  @override
  String get runExtend => 'Tambah 15 menit';

  @override
  String get runUntil => 'Sisa waktu (menit)';

  @override
  String get runApply => 'Atur sisa waktu';

  @override
  String get runUpdate => 'Ubah perkiraan';

  @override
  String get runReset => 'Pakai durasi rencana';

  @override
  String get runClear => 'Hapus perkiraan';

  @override
  String get runChanged => 'Kartu tayang sudah berubah. Periksa lagi waktunya.';

  @override
  String get runOmit => 'Lewati segmen ini';

  @override
  String get runOmitCard => 'Lewati kartu ini';

  @override
  String get runOmitVideo => 'Lewati video ini';

  @override
  String get runRestore => 'Pulihkan segmen';

  @override
  String get runRestoreCard => 'Pulihkan kartu';

  @override
  String get runOmitted => 'Dilewati';

  @override
  String get runScope => 'Hanya untuk ibadah ini';

  @override
  String get runGoNext => 'Akhiri segmen ini…';

  @override
  String get runGoCard => 'Lewati video yang tayang…';

  @override
  String runTake(String name) {
    return 'Tayangkan $name sekarang';
  }

  @override
  String get runReviewTake => 'Siapkan kartu ini dahulu. Tekan Spasi saat siap menayangkannya.';

  @override
  String get runAfterTake => 'Kartu ini akan langsung menggantikan tayangan saat ini';

  @override
  String get runReview => 'Segmen berikutnya';

  @override
  String get runPrepare => 'Siapkan untuk Spasi';

  @override
  String get runReturn => 'Kembali ke waktu ibadah';

  @override
  String get runSaveDurations => 'Simpan durasi';

  @override
  String runNextDay(String time) {
    return '$time (+1 hari)';
  }

  @override
  String get orderAfterLive => 'Setelah bagian ini';

  @override
  String get orderAtEnd => 'Akhir lagu';

  @override
  String get orderAddTwo => 'Ulangi 2 kali lagi';

  @override
  String get orderInsertNext => 'Tambahkan setelah bagian yang tayang';

  @override
  String serviceToday(int n) {
    return 'Ibadah ke-$n hari ini';
  }

  @override
  String get startOver => 'Mulai lagi';

  @override
  String get startOverShort => 'Mulai lagi';

  @override
  String get startOverTip => 'Atur ulang progres, timer, dan pesan Stage';

  @override
  String get startOverTitle => 'Mulai lagi ibadah ini?';

  @override
  String get startOverBody =>
      'Slide tetap tayang. Timer dan progres diatur ulang, kartu yang dilewati dipulihkan, dan pesan Stage dikosongkan.';

  @override
  String get keepGoing => 'Tetap jalankan';

  @override
  String get kindVideo => 'Video';

  @override
  String get kindPicture => 'Gambar';

  @override
  String get tileSize => 'Ukuran pratinjau slide';

  @override
  String get tileMedium => 'Pratinjau sedang';

  @override
  String slideNumber(int n) {
    return 'slide $n';
  }

  @override
  String get onAir => 'Tayang';

  @override
  String get screenAudience => 'Layar jemaat';

  @override
  String get screenBroadcast => 'Broadcast';

  @override
  String get screenStage => 'Stage';

  @override
  String asOnAir(String name) {
    return '$name seperti yang tayang';
  }

  @override
  String get arrangement => 'Susunan';

  @override
  String groupOnAir(String name) {
    return '$name: tayang';
  }

  @override
  String get clickJumps => 'Lompat ke posisi ini';

  @override
  String get countdown => 'Hitung mundur';

  @override
  String get left => 'lagi';

  @override
  String get untilVideoEnds => 'Saat video selesai';

  @override
  String thenSpaceSends(String name) {
    return 'Tekan Spasi untuk menayangkan $name';
  }

  @override
  String get layerEmpty => 'Tidak ada yang bisa dikosongkan.';

  @override
  String get serviceStrip => 'Strip ibadah';

  @override
  String get display => 'Tampilan';

  @override
  String displayTipAuto(String name, String keys) {
    return 'Preset dari kartu · $name ($keys)';
  }

  @override
  String displayTipPicked(String name, String keys) {
    return '$name sampai kartu berikutnya ($keys)';
  }

  @override
  String get displayMeta => 'Terapkan preset sekarang';

  @override
  String presetAuto(String name) {
    return 'Ikuti tampilan kartu ini ($name)';
  }

  @override
  String get presetAutoTip => 'Ikuti tampilan kartu yang tayang';

  @override
  String presetTip(String name) {
    return 'Pakai $name hingga kartu berikutnya';
  }

  @override
  String get none => 'tidak ada';

  @override
  String get psWordsOverBackground => 'teks di atas latar';

  @override
  String get psWordsOnBlack => 'teks di atas hitam';

  @override
  String get psBackgroundOnly => 'hanya latar';

  @override
  String get psAudienceOff => 'Layar jemaat kosong';

  @override
  String get psStreamBand => 'pita di bawah siaran';

  @override
  String get psStreamSame => 'teks yang sama di siaran';

  @override
  String get psStreamNothing => 'siaran kosong';

  @override
  String psStage(String name) {
    return '$name di Stage';
  }

  @override
  String get stageOnlyRow => 'Ganti tata letak Stage';

  @override
  String get stageFollows => 'Ikuti preset';

  @override
  String get stageFollowsTip => 'Pakai tata letak Stage dari preset';

  @override
  String stageOnlyTip(String name) {
    return 'Terapkan $name hanya ke output Stage ini';
  }

  @override
  String messageTipOff(String key) {
    return 'Kirim pesan ke Stage ($key)';
  }

  @override
  String messageTipOn(String text) {
    return 'Pesan Stage · $text';
  }

  @override
  String get messageMeta => 'Pesan hanya tampil di Stage';

  @override
  String messageMetaOn(String name) {
    return 'Hanya di $name';
  }

  @override
  String get chipSendsTip => 'Tampilkan di Stage';

  @override
  String get timer => 'Timer';

  @override
  String get timerTipOff => 'Buka timer';

  @override
  String timerTipOn(String text) {
    return 'Timer · $text';
  }

  @override
  String get timerMeta => 'Stage';

  @override
  String get timerRunning => 'Berjalan';

  @override
  String get timerReady => 'Siap';

  @override
  String get timerOver => 'Lewat waktu';

  @override
  String resetTip(String name) {
    return 'Kembalikan $name ke awal';
  }

  @override
  String get audioTipOff => 'Putar musik';

  @override
  String get audioTipOn => 'Musik dan level audio';

  @override
  String get audioMeta => 'Musik dan video';

  @override
  String get deviceMissingShort => 'Tanpa perangkat';

  @override
  String get videoSoundShort => 'Suara video';

  @override
  String musicList(String name, int n) {
    return 'Musik: $name, $n lagu';
  }

  @override
  String get chooseMusic => 'Pilih daftar musik';

  @override
  String get playFirst => 'Putar trek pertama';

  @override
  String propOffTip(String name) {
    return 'Kosongkan $name dari tayangan';
  }

  @override
  String get videoAgain => 'Putar ulang video';

  @override
  String videoOf(int a, int b) {
    return 'video $a dari $b';
  }

  @override
  String get dayMon => 'Senin';

  @override
  String get dayTue => 'Selasa';

  @override
  String get dayWed => 'Rabu';

  @override
  String get dayThu => 'Kamis';

  @override
  String get dayFri => 'Jumat';

  @override
  String get daySat => 'Sabtu';

  @override
  String get daySun => 'Minggu';

  @override
  String get newTemplateName => 'Tambah templat';

  @override
  String get newRundown => 'Tambah rundown';

  @override
  String get newRundownTip => 'Mulai dari kosong atau gunakan templat';

  @override
  String get rundowns => 'Rundown';

  @override
  String fromTemplateNamed(String name) {
    return 'dari $name';
  }

  @override
  String get templates => 'Templat';

  @override
  String get newTemplateTip => 'Tambah templat';

  @override
  String templateMeta(int n, int m) {
    return '$n segmen · $m kartu';
  }

  @override
  String get displayPresets => 'Preset tampilan';

  @override
  String get outputs => 'Output';

  @override
  String get archive => 'Arsip ProPresenter';

  @override
  String get templateHead => 'Templat · Perubahan berlaku di rundown terkait';

  @override
  String get archiveHead => 'ProPresenter · Hanya baca';

  @override
  String get rundownHead => 'Perubahan terlihat di Live';

  @override
  String get fromTemplate => 'Dari templat';

  @override
  String get fromTemplateTip => 'Kartu ini berasal dari templat';

  @override
  String removeCardTip(String shortcut, String earlier, String later) {
    return 'Delete menghapus kartu dan $shortcut memulihkannya. Gunakan $earlier atau $later untuk memindahkannya.';
  }

  @override
  String removeNamed(String name) {
    return 'Hapus $name';
  }

  @override
  String get dropDecks => 'Tambah presentasi';

  @override
  String get dropAnnouncements => 'Tambah media';

  @override
  String get dropSongs => 'Tambah lagu atau bacaan';

  @override
  String get nothingOnAir => 'Tidak ada yang tayang';

  @override
  String get readOnlyAudience => 'Pratinjau layar jemaat';

  @override
  String get slidesSentInLive => 'Tekan F12 untuk kembali ke Live';

  @override
  String get inspectorFromPlan => 'Dari myPlan';

  @override
  String inspectorDestination(String name) {
    return 'Tujuan · $name';
  }

  @override
  String planReview(int count) {
    return 'myPlan · $count kartu perlu dicek';
  }

  @override
  String get planMarkReviewed => 'Tandai sudah dicek';

  @override
  String get fileSyncQueue => 'Sinkronisasi berkas';

  @override
  String get fileSyncDown => 'Ke booth';

  @override
  String get fileSyncUp => 'Ke myPlan';

  @override
  String get fileSyncQueued => 'Dalam antrean';

  @override
  String get fileSyncRetry => 'Menunggu percobaan ulang';

  @override
  String get fileSyncWaiting => 'Menunggu koneksi';

  @override
  String get fileSyncPaused => 'Dijeda selama Live';

  @override
  String get fileSyncChecking => 'Memeriksa berkas';

  @override
  String get fileSyncPlacing => 'Menyiapkan kartu';

  @override
  String get fileSyncSelected => 'myPlan akan mengisi kartu ini secara otomatis.';

  @override
  String get fileSyncReserved => 'myPlan sedang mengisi kartu ini. Anda bisa menyunting kartu lain.';

  @override
  String get planReviewed => 'Sudah dicek';

  @override
  String get planReviewLocal => 'Tandai sudah dicek untuk sesi ini';

  @override
  String get planReviewAgain => 'Tandai untuk dicek lagi';

  @override
  String get inspectorOptions => 'Pengaturan kartu';

  @override
  String get inspectorAppearance => 'Tampilan kartu';

  @override
  String inspectorFollow(String time) {
    return 'Ikuti segmen · $time';
  }

  @override
  String get inspectorResetLayout => 'Pengaturan tata letak pada kartu ini akan dihapus. Kartu lain tetap sama.';

  @override
  String get inspectorTiming => 'Pergantian slide';

  @override
  String get inspectorPresetScope => 'Menyimpan preset ini mengubah tampilan semua kartu yang memakainya';

  @override
  String get inspectorPreviewUnavailable => 'Pratinjau belum tersedia';

  @override
  String get inspectorItem => 'Detail kartu';

  @override
  String get inspectorLibrary => 'Pustaka';

  @override
  String get inspectorLibraryTip => 'Tambahkan materi ke rundown';

  @override
  String get inspectorEditHint => 'Pilih kartu di rundown untuk mengeditnya';

  @override
  String get inspectorEmpty => 'Pilih kartu di rundown';

  @override
  String inSegment(String name) {
    return 'di $name';
  }

  @override
  String get editInTemplate => 'Ubah di templat';

  @override
  String get asAudienceShows => 'Pratinjau kartu';

  @override
  String get thePicture => 'gambarnya';

  @override
  String firstSlideOn(String name) {
    return '$name · Slide pertama di layar jemaat';
  }

  @override
  String get change => 'Ubah';

  @override
  String get changeDisplayTip => 'Buka preset';

  @override
  String get background => 'Latar';

  @override
  String get backgroundNoneMedia => 'Tanpa latar · Layar penuh';

  @override
  String get backgroundNone => 'Tidak ada';

  @override
  String get inLive => 'Di Live';

  @override
  String inLiveSentence(String name) {
    return 'Di $name. Pilih kartu di Live untuk menayangkannya.';
  }

  @override
  String get slidesTitle => 'Slide';

  @override
  String get libraryHint => 'Cari di pustaka';

  @override
  String get libraryImportFile => 'Impor file…';

  @override
  String get libraryAddsTo => 'Tambahkan ke akhir segmen tanpa menayangkannya';

  @override
  String get importDeck => 'Impor PDF atau PowerPoint…';

  @override
  String get add => 'Tambah';

  @override
  String get addTip => 'Tambahkan ke rundown tanpa menayangkannya';

  @override
  String get displayPreset => 'Preset tampilan';

  @override
  String get stageKeepsOwn => 'Tata letak tetap';

  @override
  String get presetApplyLine => 'Pilih Terapkan untuk memperbarui layar';

  @override
  String get editLyricsAction => 'Ubah lirik';

  @override
  String get editSlidesAction => 'Ubah slide';

  @override
  String get addMedia => 'Tambah media…';

  @override
  String get addMediaTitle => 'Tambah media';

  @override
  String get replace => 'Ganti';

  @override
  String get replaceMediaTip => 'Ganti media kartu ini. Tayangan tetap sama.';

  @override
  String get replaceBackgroundTip => 'Ganti latar ini di semua slide lagu yang memakainya';

  @override
  String get addSegment => 'Tambah segmen';

  @override
  String get newSegmentName => 'Segmen baru';

  @override
  String get segmentAdded => 'Segmen ditambahkan';

  @override
  String get segmentUndoChanged => 'Segmen berubah. Periksa urutannya sebelum mengedit.';

  @override
  String get segmentName => 'Nama segmen';

  @override
  String get rdRenameCard => 'Ganti judul kartu';

  @override
  String get rdCardTitle => 'Judul kartu';

  @override
  String get rdRenameSegment => 'Ganti nama segmen';

  @override
  String get rdRenameService => 'Ganti nama ibadah';

  @override
  String get rdRenameTemplate => 'Ganti nama templat';

  @override
  String get rdSaveTitle => 'Simpan nama';

  @override
  String get rdUseSource => 'Pakai judul asli';

  @override
  String get rdCardTitleHint => 'Judul di myPlan ikut berubah. Pustaka tetap sama.';

  @override
  String get rdTemplateTitleHint => 'Judul baru berlaku di semua ibadah yang memakai kartu templat ini';

  @override
  String get rdMissingTitle => 'Masukkan nama';

  @override
  String get rdTitleLimit => 'Gunakan maksimal 160 karakter';

  @override
  String get rdTitleConflict => 'Nama atau sumbernya berubah. Periksa nama terbaru sebelum mencoba lagi.';

  @override
  String rdCurrentTitle(String name) {
    return 'Nama yang tersimpan kini “$name”';
  }

  @override
  String get rdNameDraft => 'Ada draf judul';

  @override
  String get rdKeepSavedName => 'Pakai nama tersimpan';

  @override
  String get rdReplaceName => 'Ganti dengan draf';

  @override
  String get rdChangedSource => 'Sumber kartu berubah. Salin teks yang masih diperlukan sebelum menutup draf.';

  @override
  String get rdNameUnconfirmed => 'Booth belum mengonfirmasi nama ini. Draf Anda masih ada.';

  @override
  String get rdRetryName => 'Coba simpan lagi';

  @override
  String get rdNameConfirmed => 'Nama sudah tersimpan di booth';

  @override
  String get rdNameSaving => 'Menyimpan nama…';

  @override
  String get rdTitleSaved => 'Judul kartu tersimpan';

  @override
  String get segmentRenamed => 'Nama segmen tersimpan';

  @override
  String get segmentRenameTip => 'Ganti nama segmen';

  @override
  String get segmentRename => 'Ganti nama';

  @override
  String get segmentRemove => 'Hapus segmen';

  @override
  String segmentActions(String name) {
    return 'Tindakan untuk $name';
  }

  @override
  String cardShortcut(String action) {
    return '$action · Klik ganda pada kartu';
  }

  @override
  String get cardEarlier => 'Pindah lebih awal';

  @override
  String get cardLater => 'Pindah lebih akhir';

  @override
  String get cardUp => 'Naikkan';

  @override
  String get cardDown => 'Turunkan';

  @override
  String get segmentUp => 'Geser ke atas';

  @override
  String get segmentDown => 'Geser ke bawah';

  @override
  String segmentMoved(String name) {
    return '$name dipindahkan';
  }

  @override
  String get segmentRemoveTip => 'Hapus segmen dan kartunya. Urungkan untuk mengembalikan.';

  @override
  String get segmentKeepTip => 'Hapus kartu bawaan di templat';

  @override
  String segmentRemoved(String name) {
    return '$name dihapus';
  }

  @override
  String get lyricCheck => 'Olah lirik';

  @override
  String get lyricScopeWords => 'Periksa kata dan ejaan';

  @override
  String lyricChorusReason(int n) {
    return 'Muncul $n kali dalam lagu. Tandai semuanya sebagai reff (Chorus)?';
  }

  @override
  String lyricRename(String name) {
    return 'Ganti penanda menjadi “$name”?';
  }

  @override
  String get lyricKeepLabelTip => 'Biarkan. Mempertahankan penanda lagu ini. Lirik tidak berubah.';

  @override
  String lyricAcceptLabelTip(String name) {
    return 'Terima. Mengganti penanda di lagu ini menjadi “$name”. Lirik dan urutannya tetap sama.';
  }

  @override
  String get lyricScopeSlides => 'Bagi lirik per slide';

  @override
  String get lyricReviewDone => 'Tidak ada saran perubahan';

  @override
  String get lyricChecking => 'Mencocokkan referensi lirik…';

  @override
  String get lyricReferenceMatched => 'Referensi cocok';

  @override
  String get lyricReferenceNoMatch => 'Referensi tidak ditemukan';

  @override
  String get lyricReferenceUnavailable => 'Layanan referensi lirik tidak tersedia. Coba lagi.';

  @override
  String get lyricUnchecked => 'Belum diperiksa';

  @override
  String get lyricUncheckedSave => 'Tidak ada internet. Simpan lagu sekarang, periksa liriknya nanti.';

  @override
  String get planFindUnchecked => 'Lirik belum diperiksa. Sambungkan internet, lalu pilih Olah lirik.';

  @override
  String get lyricInternetUnavailable => 'Koneksi internet tidak tersedia. Sambungkan kembali lalu pilih Olah lirik.';

  @override
  String get lyricReviewChanged => 'Lirik berubah. Cek lagi.';

  @override
  String get verseNumbers => 'Nomor ayat';

  @override
  String get translationInReference => 'Nama terjemahan di rujukan';

  @override
  String get scriptureFormat => 'Format ayat';

  @override
  String get picScript => 'Naskah PIC';

  @override
  String get picScriptHint => 'Ketik naskah bacaan di sini. Siapkan slide secara terpisah.';

  @override
  String get picScriptSaved => 'Naskah disimpan. Slide tetap sama.';

  @override
  String get picScriptLimit => 'Gunakan maksimal 20.000 karakter.';

  @override
  String get sungSaved => 'Bahasa nyanyian disimpan untuk kartu ini.';

  @override
  String get speakerTopic => 'Judul atau topik';

  @override
  String get speakerTopicHint => 'Judul khotbah, seminar, atau sesi';

  @override
  String get speakerSaved => 'Pembicara dan judul disimpan.';

  @override
  String get deleteRundown => 'Hapus rundown';

  @override
  String get deleteTemplate => 'Hapus templat';

  @override
  String get deleteRequested => 'Diminta dihapus';

  @override
  String deleteRequestedBy(String name) {
    return '$name meminta rundown ini dihapus.';
  }

  @override
  String get deleteRequestKeep => 'Tetap simpan';

  @override
  String deleteRequestKept(String name) {
    return '“$name” tetap disimpan.';
  }

  @override
  String get deleteLibrarySource => 'Hapus dari Pustaka';

  @override
  String get deleteRundownBody => 'Templat dan semua isi Pustaka tetap ada. Tindakan ini tidak dapat dibatalkan.';

  @override
  String get deleteTemplateBody =>
      'Semua rundown yang menggunakan templat ini tetap menyimpan kartu dan tata letaknya. Tindakan ini tidak dapat dibatalkan.';

  @override
  String get deleteSourceBody =>
      'Sumber dan semua slide di dalamnya akan dihapus dari Pustaka. Tindakan ini tidak dapat dibatalkan.';

  @override
  String deleteDocumentTitle(String name) {
    return 'Hapus “$name”?';
  }

  @override
  String deleteDocumentActions(String name) {
    return 'Tindakan untuk $name';
  }

  @override
  String deleteDocumentDone(String name) {
    return '“$name” dihapus.';
  }

  @override
  String get deleteDocumentLive => 'Masih digunakan di Live. Akhiri Live sebelum menghapus.';

  @override
  String deleteSourceInUse(String name) {
    return 'Lepaskan sumber ini dari “$name” sebelum menghapusnya dari Pustaka.';
  }

  @override
  String get deleteSourceLinked => 'Sumber masih digunakan dalam rundown, templat, atau daftar putar.';

  @override
  String get deleteDocumentChanged => 'Isi sudah berubah. Periksa lagi sebelum menghapus.';

  @override
  String get deleteDocumentFailed => 'Penghapusan belum terkonfirmasi. Periksa koneksi dan daftar.';

  @override
  String get lyricCheckerBusy => 'Pemeriksaan lirik lain masih berjalan. Tunggu sampai selesai, lalu pilih Olah Lirik.';

  @override
  String get lyricRulesUnavailable => 'Aturan ejaan belum dimuat. Periksa instalasi jika masalah berlanjut.';

  @override
  String get lyricReviewFailed => 'Lirik belum bisa diperiksa. Coba lagi.';

  @override
  String get libraryMediaAll => 'Semua media';

  @override
  String get libraryMediaBackgrounds => 'Latar';

  @override
  String get librarySongArt => 'Koleksi latar';

  @override
  String get libraryBackgroundFiles => 'File latar';

  @override
  String get tabSongArtTip =>
      'Koleksi latar. Menampilkan latar bawaan aplikasi dan latar buatan gereja Anda. Tampilan layar tidak berubah.';

  @override
  String get tabBackgroundFilesTip =>
      'File latar. Menampilkan gambar dan video yang Anda impor sebagai latar. Tampilan layar tidak berubah.';

  @override
  String get libraryMediaStandalone => 'Poster & video';

  @override
  String get libraryImportBackground => 'Impor latar';

  @override
  String get libraryNoBackgrounds => 'Belum ada file latar';

  @override
  String get libraryMediaMotion => 'Latar bergerak';

  @override
  String get libraryMediaStill => 'Latar diam';

  @override
  String get clipEdit => 'Atur pemutaran';

  @override
  String get clipApply => 'Terapkan ke kartu';

  @override
  String get clipScope => 'Perubahan berlaku saat kartu ini tayang lagi';

  @override
  String get clipDefaults => 'Pakai setelan bawaan';

  @override
  String get clipSaved => 'Pemutaran kartu tersimpan';

  @override
  String get clipChanged => 'File atau pengaturannya berubah. Buka ulang kartu.';

  @override
  String get clipFraming => 'Bingkai';

  @override
  String get clipFit => 'Muat utuh';

  @override
  String get clipFill => 'Penuhi';

  @override
  String get clipFitTip => 'Tampilkan gambar utuh';

  @override
  String get clipFillTip => 'Potong tepi agar layar penuh';

  @override
  String get clipAfter => 'Saat video selesai';

  @override
  String get clipHold => 'Tahan gambar terakhir';

  @override
  String get clipLoop => 'Ulangi klip';

  @override
  String get clipNext => 'Picu tayangan berikutnya';

  @override
  String get clipAdvanceTip => 'Cue berikutnya otomatis tayang';

  @override
  String get clipTrim => 'Potong klip';

  @override
  String get clipZoomIn => 'Perbesar pilihan';

  @override
  String get clipZoomOut => 'Lihat garis waktu penuh';

  @override
  String get clipPlaySelection => 'Putar klip';

  @override
  String get clipPlayFromHere => 'Putar dari sini';

  @override
  String get clipResume => 'Lanjutkan klip';

  @override
  String get clipReplay => 'Putar ulang klip';

  @override
  String get clipGoStart => 'Ke awal klip';

  @override
  String get clipGoEnd => 'Ke akhir klip';

  @override
  String get clipPreviewSilent => 'Pratinjau tanpa suara';

  @override
  String get clipPosition => 'Posisi pratinjau';

  @override
  String get clipMarkStart => 'Mulai di sini';

  @override
  String get clipMarkEnd => 'Akhiri di sini';

  @override
  String get clipSeekHint => 'Pilih posisi untuk melihat adegan. Geser kedua ujung untuk memotong klip.';

  @override
  String get clipNeedsBooth => 'Geser penanda untuk melihat adegan. Perbarui aplikasi booth untuk memutar klip di Web.';

  @override
  String get clipPreviewRetry => 'Pratinjau terhenti. Coba putar lagi.';

  @override
  String get clipIn => 'Mulai';

  @override
  String get clipOut => 'Akhir';

  @override
  String get clipFormat => 'Masukkan menit dan detik, misalnya 1:24,5';

  @override
  String get clipRangeError => 'Pilih waktu akhir setelah waktu mulai dan dalam durasi video.';

  @override
  String get clipVolume => 'Volume (%)';

  @override
  String get clipFade => 'Pudar audio (ms)';

  @override
  String get clipAudioRange => 'Volume 0–150%. Durasi pudar 0–5000 ms.';

  @override
  String get clipMuted => 'Tanpa suara';

  @override
  String get clipNoAudio => 'Tanpa trek audio';

  @override
  String get clipRetry => 'Muat ulang';

  @override
  String get clipUnavailable => 'Pratinjau tidak tersedia';

  @override
  String get clipDecode => 'File tidak terbaca';

  @override
  String get clipInvalid => 'Periksa batas klip';

  @override
  String clipFindDecode(String file) {
    return '“$file” tidak terbaca. Pilih file lain.';
  }

  @override
  String clipFindRange(String file) {
    return 'Batas klip melebihi durasi “$file”. Atur pemutaran.';
  }

  @override
  String get clipReplace => 'Ganti file';

  @override
  String clipReplaceFor(String name) {
    return 'Ganti file di “$name”';
  }

  @override
  String get clipReplaceHint => 'Beralih antara gambar dan video mereset pemutaran kartu ini';

  @override
  String get clipReplaceRange => 'Video baru diputar utuh. Pengaturan lain tetap sama.';

  @override
  String get clipReplaceKeep => 'Pengaturan pemutaran kartu ini tetap sama';

  @override
  String get clipReplaced => 'File diganti';

  @override
  String get clipNewFileLive => 'Tayangkan file baru';

  @override
  String clipReplacement(String file) {
    return 'File baru · $file';
  }

  @override
  String get clipReview => 'Periksa file sebelum diputar';

  @override
  String clipReviewOutput(String name) {
    return 'Pratinjau di $name';
  }

  @override
  String get clipLength => 'Durasi klip';

  @override
  String get clipUnknownLength => 'Durasi tidak diketahui. Putar dari awal.';

  @override
  String get clipLiveSaved => 'Kartu sudah diubah. Putar ulang memakai klip yang sedang tayang.';

  @override
  String get pictureLiveSaved => 'Perubahan gambar berlaku saat kartu ditayangkan ulang';

  @override
  String get clipPlaySaved => 'Tayangkan versi baru';

  @override
  String clipSavedRange(String start, String end) {
    return 'Tersimpan · $start–$end';
  }

  @override
  String get clipToEnd => 'selesai';

  @override
  String get clipReplayLive => 'Putar ulang klip yang sedang tayang';

  @override
  String get clipLiveError => 'File tidak bisa diputar. Periksa kartu di Edit.';

  @override
  String clipAutomaticTarget(String name) {
    return 'Saat video selesai, “$name” otomatis tayang';
  }

  @override
  String get clipScreen => 'Layar pratinjau';

  @override
  String get clipLoadError => 'Periksa file atau pilih file lain';

  @override
  String get clipNoSave => 'Kartu ini hanya bisa dilihat. Sambungkan kembali dengan akses edit untuk menyimpan.';

  @override
  String get segMedia => 'Musik, latar & hitung mundur';

  @override
  String get segSaved => 'Musik, latar & hitung mundur disimpan';

  @override
  String get segSave => 'Simpan segmen';

  @override
  String get segChanged => 'Segmen berubah. Buka lagi editor.';

  @override
  String get segCurrent => 'Perubahan berlaku saat kartu tayang kembali';

  @override
  String get segTimingHint =>
      'Waktu baru berlaku saat kartu berikutnya tayang. Di Live, Anda juga bisa menayangkan ulang kartu ini.';

  @override
  String get segTimingAtTake =>
      'Durasi baru berlaku mulai slide berikutnya. Pilih ulang slide ini untuk memakainya sekarang.';

  @override
  String get segTimingOnSlide => 'Durasi baru berlaku mulai slide berikutnya.';

  @override
  String get segReplaySlide => 'Tayangkan ulang slide';

  @override
  String get segReplaySlideHint => 'Tampilkan lagi slide yang sedang tayang dengan durasi tersimpan.';

  @override
  String get segMediaNext =>
      'Perubahan berlaku mulai slide berikutnya. Untuk menampilkannya sekarang, terapkan di Live.';

  @override
  String get segTimingNext => 'Waktu baru berlaku saat kartu berikutnya tayang';

  @override
  String get segRestartCard => 'Tayangkan ulang kartu';

  @override
  String get segRestartCardHint => 'Putar ulang kartu ini dengan pengaturan tersimpan';

  @override
  String get segSaveStart => 'Simpan & mulai hitung mundur';

  @override
  String get segSaveStop => 'Simpan & hentikan hitung mundur';

  @override
  String get segSaveUpdate => 'Simpan & perbarui hitung mundur';

  @override
  String get segLiveTimerHint => 'Segmen sedang tayang. Hanya hitung mundur yang langsung berubah.';

  @override
  String get segSavedCheckLive => 'Segmen tersimpan. Periksa hitung mundur di Live.';

  @override
  String get segApplyHint => 'Simpan di sini. Di Live, terapkan perubahan atau tayangkan kartu berikutnya.';

  @override
  String get segNextCard => 'Berlaku saat kartu lain di segmen ini tayang';

  @override
  String get segNeedsCard => 'Tambah kartu ke segmen ini untuk menjalankan medianya';

  @override
  String get segPending => 'Perubahan belum tayang';

  @override
  String get segApplyNow => 'Terapkan media';

  @override
  String get segTimerStart => 'Mulai hitung mundur';

  @override
  String get segTimerUpdate => 'Perbarui hitung mundur';

  @override
  String get segTimerRemove => 'Hapus hitung mundur';

  @override
  String get segScope => 'Berlaku untuk semua kartu di segmen ini';

  @override
  String get segCopy => 'Salin dari segmen';

  @override
  String get segSequence => 'Waktu slide & kartu';

  @override
  String get segAdvance => 'Pergantian slide dan kartu';

  @override
  String get segWait => 'Tetap tampil';

  @override
  String get segWaitVideo => 'Tahan gambar terakhir';

  @override
  String get segAfter => 'Sesuai durasi';

  @override
  String segTimed(String time) {
    return 'Lanjut setelah $time detik';
  }

  @override
  String segSlideTimed(String time) {
    return '$time detik per slide';
  }

  @override
  String get segVideoNext => 'Lanjut ke kartu berikutnya';

  @override
  String get segLoopClip => 'Ulangi video';

  @override
  String get segLoopCard => 'Ulangi slide';

  @override
  String get segFollow => 'Ikuti waktu segmen';

  @override
  String segRule(String rule) {
    return 'Dari segmen · $rule';
  }

  @override
  String get segDuration => 'Detik per slide';

  @override
  String get segPictureSeconds => 'Durasi gambar (detik)';

  @override
  String get segInvalidSeconds => 'Masukkan detik dalam bilangan bulat dari 1 hingga 86.400';

  @override
  String get segPerSlide => 'Detik per slide';

  @override
  String get segPictureEdit => 'Atur tayangan gambar';

  @override
  String segOverrideCount(String count) {
    return 'Kartu dengan waktu tayang sendiri · $count';
  }

  @override
  String get segMediaTiming => 'Video mengikuti batas klip di Atur pemutaran';

  @override
  String get segRepeat => 'Ulangi segmen';

  @override
  String get segRepeating => 'Berulang';

  @override
  String get segBlocksAdvance => 'Pergantian otomatis berhenti di kartu ini';

  @override
  String get segTemplateTiming => 'Ubah waktu kartu ini di templat';

  @override
  String get segCheckTiming => 'Waktu kartu berubah. Buka kembali “Musik, latar & hitung mundur”.';

  @override
  String get segReplaceDraft => 'Pengaturan yang belum disimpan akan diganti';

  @override
  String get segResetDraft => 'Kembalikan pengaturan tersimpan?';

  @override
  String segCopyDraft(String name) {
    return 'Salin pengaturan dari $name?';
  }

  @override
  String get segRestore => 'Kembalikan';

  @override
  String get segWrapHint => 'Dari kartu terakhir, kembali ke awal segmen';

  @override
  String get segStopHint => 'Slide terakhir tetap tampil sampai Anda beralih ke segmen berikutnya';

  @override
  String get segAutoAdvance => 'Putar otomatis';

  @override
  String get segSpaceHint => 'Di Live, tekan Spasi untuk menampilkan slide atau gambar berikutnya';

  @override
  String get segPictureTimeHint => 'Untuk durasi khusus, buka Pergantian gambar pada kartu gambar';

  @override
  String get segPlayOnce => 'Kartu berikutnya otomatis tayang saat klip berakhir';

  @override
  String get segVideoStopHint =>
      'Tidak ada kartu berikutnya yang bisa ditayangkan di segmen ini. Gambar terakhir tetap tampil.';

  @override
  String get segStartView => 'Awal hitung mundur';

  @override
  String get segStartHint => 'Hitung mundur di pratinjau menunjukkan durasi awal. Live tidak berubah.';

  @override
  String segTrackLabel(int index, int total) {
    return 'Lagu $index dari $total';
  }

  @override
  String segVolumeLabel(int value) {
    return 'Volume $value%';
  }

  @override
  String get segMediaSaved => 'Tersimpan';

  @override
  String get segHiddenTimer => 'Hitung mundur disembunyikan';

  @override
  String get segHideAtEnd => 'Sembunyikan';

  @override
  String segScreens(int count) {
    return '$count layar';
  }

  @override
  String segMusicCount(int count) {
    return 'Musik · $count lagu';
  }

  @override
  String get segMusicPlaying => 'Musik diputar';

  @override
  String get segMusicStarting => 'Memuat musik…';

  @override
  String get segMusicStopped => 'Musik berhenti';

  @override
  String get segMusicMuted => 'Musik tanpa suara';

  @override
  String get segActive => 'Aktif';

  @override
  String get segAutoHold => 'Menunggu operator';

  @override
  String get segMusic => 'Musik pengiring';

  @override
  String get segWithMusic => 'Putar musik segmen';

  @override
  String get segMusicAcross => 'Musik berlanjut saat kartu berganti dalam segmen ini';

  @override
  String get segChooseMusic => 'Pilih lagu';

  @override
  String get segImportMusic => 'Tambah audio';

  @override
  String get segMusicTip => 'Musik dijeda selama video bersuara. Musik berlanjut setelah video.';

  @override
  String get segMusicVolume => 'Volume musik (%)';

  @override
  String get segLogo => 'Logo';

  @override
  String get segWithLogo => 'Tampilkan logo';

  @override
  String get segChooseLogo => 'Pilih gambar';

  @override
  String get reloadMedia => 'Muat ulang pustaka media';

  @override
  String get mediaLoadFailed => 'Pustaka media tidak dapat dimuat. Coba lagi.';

  @override
  String get segImportLogo => 'Tambah gambar';

  @override
  String get segOpacity => 'Opasitas logo (%)';

  @override
  String get segLogoTip => 'Gunakan PNG transparan. Proporsi logo tetap.';

  @override
  String get segUseLibrary => 'Tambahkan file melalui “Musik, latar & hitung mundur” di komputer booth';

  @override
  String get segAssetError => 'File gagal dibuka. Pilih file lain.';

  @override
  String get segAssetEmpty => 'File tidak ditemukan';

  @override
  String segMissingFile(String name) {
    return 'Tidak ditemukan · $name';
  }

  @override
  String get segPercentError => 'Masukkan nilai 0 sampai 100';

  @override
  String get segTimer => 'Hitung mundur';

  @override
  String get segWithTimer => 'Tampilkan hitung mundur';

  @override
  String get segTimerLength => 'Durasi (menit:detik)';

  @override
  String get segTimerLabel => 'Teks pendamping (opsional)';

  @override
  String get segTimerExample => 'Ibadah dimulai dalam';

  @override
  String get segTimeError => 'Masukkan durasi 0:01 sampai 24:00:00';

  @override
  String get segCaptionError => 'Gunakan maksimal 120 karakter dalam satu baris';

  @override
  String get segTextStyle => 'Gaya teks';

  @override
  String get segTextColor => 'Warna teks';

  @override
  String get segBold => 'Angka tebal';

  @override
  String get segBacking => 'Latar kontras';

  @override
  String get segPosition => 'Posisi dan ukuran';

  @override
  String get segPositionReset => 'Atur ulang posisi dan ukuran';

  @override
  String get segRestoreSaved => 'Kembalikan pengaturan segmen yang tersimpan';

  @override
  String get segOutput => 'Layar output';

  @override
  String get segAll => 'Semua kecuali Stage';

  @override
  String get segIndividual => 'Pilih layar';

  @override
  String get segOneOutput => 'Pilih minimal satu layar.';

  @override
  String get segOutputMissing => 'Output tidak tersedia. Pilih layar lain.';

  @override
  String get segLinked => 'Semua output kecuali Stage memakai ukuran dan posisi ini';

  @override
  String get segPerOutput => 'Atur posisi tiap layar';

  @override
  String get segDrag => 'Seret untuk memindahkan. Seret pegangan untuk mengubah ukuran.';

  @override
  String get segKeys =>
      'Panah menggeser 1 px. Shift menggeser 10 px. Ctrl mengubah ukuran. Alt menonaktifkan pelekatan.';

  @override
  String get segBlank => 'Layar kosong';

  @override
  String get segLive => 'Musik, latar, dan hitung mundur segmen berhenti';

  @override
  String get segControl => 'Kontrol segmen';

  @override
  String get segPauseAdvance => 'Jeda pergantian slide';

  @override
  String get segResumeAdvance => 'Lanjutkan pergantian slide';

  @override
  String get segAdvancePaused => 'Pergantian dijeda';

  @override
  String segSecondsLeft(int time) {
    return 'Sisa $time detik';
  }

  @override
  String get segPauseTimer => 'Jeda hitung mundur';

  @override
  String get segResumeTimer => 'Lanjutkan hitung mundur';

  @override
  String get segRestartTimer => 'Ulangi hitung mundur';

  @override
  String get segHideTimer => 'Sembunyikan hitung mundur';

  @override
  String get segShowTimer => 'Tampilkan hitung mundur';

  @override
  String get segEndTimer => 'Hentikan hitung mundur';

  @override
  String get segTimerStopped => 'Hitung mundur dijeda';

  @override
  String get segHideLogo => 'Sembunyikan logo';

  @override
  String get segShowLogo => 'Tampilkan logo';

  @override
  String get segStopMusic => 'Hentikan musik';

  @override
  String get segPlayMusic => 'Putar musik';

  @override
  String get segDucked => 'Musik dijeda selama video';

  @override
  String get segMusicPausedShort => 'Musik dijeda';

  @override
  String get segMusicError => 'Musik tidak tersedia';

  @override
  String get segLogoError => 'Logo tidak tersedia';

  @override
  String get segLast => 'Spasi ke segmen berikutnya';

  @override
  String get segPlayTracks => 'Ulangi trek audio';

  @override
  String get segMusicAdd => 'Tambah lagu';

  @override
  String get segPreviousTrack => 'Lagu sebelumnya';

  @override
  String segTrackUp(String name) {
    return 'Pindahkan $name ke atas';
  }

  @override
  String segTrackDown(String name) {
    return 'Pindahkan $name ke bawah';
  }

  @override
  String get segTrackLimit => 'Maksimal 256 lagu';

  @override
  String get segMusicLink => 'Link YouTube';

  @override
  String get segMusicLinkHint => 'Link YouTube atau YouTube Music';

  @override
  String get segMusicLinkAdd => 'Tambah lagu dari link';

  @override
  String get segMusicLinkAddTip =>
      'Tambah lagu dari link. Menambahkan lagu dari link ini ke akhir daftar musik. Belum ada yang disimpan sampai Anda menyimpan segmen.';

  @override
  String get segMusicLinkTip =>
      'Bisa link lagu, playlist, atau album. Booth mengunduh lagunya lebih dulu, lalu memutarnya tanpa internet.';

  @override
  String segMusicDownloading(int ready, int total) {
    return 'Lagu YouTube sedang diunduh · $ready dari $total siap';
  }

  @override
  String segMusicFailed(String title) {
    return 'Lagu tidak dapat diunduh · $title. Booth mencoba lagi.';
  }

  @override
  String segMusicLinkAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count lagu ditambahkan',
      zero: 'Semua lagu dari link ini sudah ada di daftar',
    );
    return '$_temp0';
  }

  @override
  String get segMusicLinkFailed => 'Booth tidak dapat membuka link ini. Periksa link dan koneksi internet booth.';

  @override
  String get segMusicLinkInvalid => 'Tempel link dari youtube.com, music.youtube.com, atau youtu.be.';

  @override
  String get segMusicShuffle => 'Acak urutan lagu';

  @override
  String get segMusicCrossfade => 'Transisi antarlagu (detik)';

  @override
  String get segCrossfadeError => 'Isi transisi antarlagu dari 0 sampai 20 detik.';

  @override
  String segAllTracks(int count) {
    return 'Tampilkan semua $count lagu';
  }

  @override
  String segAllTracksTip(int count) {
    return 'Tampilkan semua $count lagu. Menampilkan semua lagu di daftar musik. Musik tidak berubah.';
  }

  @override
  String get segFewerTracks => 'Tampilkan lebih sedikit';

  @override
  String get segFewerTracksTip =>
      'Tampilkan lebih sedikit. Hanya menampilkan 8 lagu pertama dari daftar. Musik tidak berubah.';

  @override
  String get segRemoveTracks => 'Hapus semua lagu';

  @override
  String get segRemoveTracksTip =>
      'Hapus semua lagu. Mengeluarkan semua lagu dari daftar musik. File tetap ada di pustaka media. Urungkan mengembalikan lagunya. Belum ada yang disimpan sampai Anda menyimpan segmen.';

  @override
  String segTracksRemoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count lagu dikeluarkan dari daftar');
    return '$_temp0';
  }

  @override
  String get segRemoveTracksUndoTip =>
      'Urungkan. Mengembalikan lagu tadi ke daftar musik. Belum ada yang disimpan sampai Anda menyimpan segmen.';

  @override
  String get segFirstCard => 'Hitung mundur tetap berjalan saat kartu berganti atau segmen diulang';

  @override
  String get segTimeMode => 'Mode hitung mundur';

  @override
  String get segFromDuration => 'Durasi';

  @override
  String get segUntilClock => 'Jam tertentu';

  @override
  String get segEndClock => 'Berakhir hari ini (jam:menit)';

  @override
  String segBoothNow(String time) {
    return 'Sekarang pukul $time di booth';
  }

  @override
  String get segClockError => 'Masukkan waktu antara 00:00 dan 23:59';

  @override
  String get segClockHelp => 'Mengikuti jam booth hari ini. Jika waktunya sudah lewat, hitung mundur langsung selesai.';

  @override
  String get segAtZero => 'Saat waktu habis';

  @override
  String get segAtZeroHide => 'Sembunyikan hitung mundur';

  @override
  String get segAtZeroLabel => 'Tampilkan pesan';

  @override
  String get segFinishText => 'Teks akhir';

  @override
  String get segFinishExample => 'Ibadah segera dimulai';

  @override
  String get segReviewEnd => 'Lihat pesan akhir';

  @override
  String get segReviewTime => 'Lihat hitung mundur';

  @override
  String get segTimerDone => 'Waktu habis';

  @override
  String get segTimerEndHint => 'Pemutaran kartu tetap berlanjut';

  @override
  String get segClockRecheck => 'Ikuti kembali jam komputer operator';

  @override
  String get segMusicOnCard => 'Musik di kartu ini';

  @override
  String get segFollowAudio => 'Jeda saat video bersuara';

  @override
  String get segFollowPicture => 'Ikuti musik segmen';

  @override
  String get segKeepMusic => 'Lanjutkan musik';

  @override
  String get segPauseMusic => 'Jeda musik di kartu ini';

  @override
  String get segMixWarning => 'Musik dan suara video diputar bersamaan';

  @override
  String get segPictureBackground => 'Pakai latar segmen';

  @override
  String get segChooseBackground => 'Pilih gambar atau video';

  @override
  String get segBackgroundHelp => 'Video berulang tanpa suara. Kartu bisa memakai latar sendiri.';

  @override
  String get segHideBackground => 'Sembunyikan latar segmen';

  @override
  String get segShowBackground => 'Tampilkan latar segmen';

  @override
  String get segTracks => 'Daftar trek audio';

  @override
  String get segBackgroundOnly => 'Lihat latar saja';

  @override
  String get segOutputBackground =>
      'Preset ini hanya menampilkan latar. Gunakan Pilih layar untuk menambah lapisan ini.';

  @override
  String get segOutputExcluded => 'Untuk menampilkan lapisan ini, pilih layar di Layar output';

  @override
  String get segFindFile => 'Cari file atau folder';

  @override
  String get segFileNoMatch => 'Tidak ada file yang cocok';

  @override
  String get segNoTimerToday => 'Waktu ini sudah lewat. Hitung mundur langsung selesai.';

  @override
  String get segNotSaved => 'Lanjut menyunting';

  @override
  String get segDiscard => 'Buang perubahan';

  @override
  String get segDiscardPrompt => 'Buang perubahan segmen?';

  @override
  String get rdBlank => 'Mulai dari kosong';

  @override
  String get rdStarterWorship => 'Ibadah Minggu';

  @override
  String get rdStarterPrayer => 'Persekutuan doa';

  @override
  String get rdStarterChristmas => 'Ibadah Natal';

  @override
  String get rdStarterTalk => 'Seminar';

  @override
  String rdStarterLabel(String name) {
    return 'Pola · $name';
  }

  @override
  String get rdStarterHint => 'Tambahkan lagu dan file setelah rundown dibuat';

  @override
  String get rdStarterHintTemplate => 'Susunan segmen ini bisa dipakai lagi untuk ibadah berikutnya';

  @override
  String get rdAutoHint =>
      'Slide pengumuman berganti dan berulang otomatis. Ubah waktunya di “Musik, latar & hitung mundur”.';

  @override
  String get rdWelcome => 'Pembukaan';

  @override
  String get rdPraise => 'Pujian dan penyembahan';

  @override
  String get rdReading => 'Pembacaan Alkitab';

  @override
  String get rdSermon => 'Khotbah';

  @override
  String get rdResponse => 'Respons dan persembahan';

  @override
  String get rdSending => 'Berkat';

  @override
  String get rdClosing => 'Penutup';

  @override
  String get rdAnnouncements => 'Pengumuman';

  @override
  String get rdPrayer => 'Doa';

  @override
  String get rdReflection => 'Renungan';

  @override
  String get rdCarol => 'Pujian Natal';

  @override
  String get rdTalk => 'Presentasi';

  @override
  String get rdDiscussion => 'Tanya jawab';

  @override
  String get rdSource => 'Mulai dengan';

  @override
  String get rdFirst => 'Segmen pertama';

  @override
  String get rdFirstHint => 'Pengumuman';

  @override
  String get rdName => 'Nama ibadah';

  @override
  String get rdNameHint => 'Ibadah Minggu';

  @override
  String get rdTemplateName => 'Nama templat';

  @override
  String get rdTemplateSource => 'Salin segmen dari';

  @override
  String get rdTemplateTip => 'Kartu dan pengaturan segmen ikut disalin';

  @override
  String get rdDate => 'Tanggal (hh/bb/tttt)';

  @override
  String get rdDateError => 'Periksa kembali hari, bulan, dan tahun.';

  @override
  String get rdDayBack => 'Hari sebelumnya';

  @override
  String get rdDayNext => 'Hari berikutnya';

  @override
  String get rdSchedule => 'Jam ibadah (opsional)';

  @override
  String get editSaveUnconfirmed => 'Booth belum mengonfirmasi penyimpanan. Periksa rundown sebelum mencoba lagi.';

  @override
  String get editSaveFailed => 'Belum tersimpan. Periksa penyimpanan di komputer booth, lalu coba lagi.';

  @override
  String get rdOffline => 'Sambungkan kembali untuk menyimpan. Draf Anda masih ada.';

  @override
  String get rdClockFormat => 'jj:mm';

  @override
  String get rdStarts => 'Jam mulai';

  @override
  String get rdEnds => 'Jam selesai';

  @override
  String get rdStartTip => 'Hitung mundur bisa mengikuti jam mulai ibadah';

  @override
  String get rdCreate => 'Buat rundown';

  @override
  String get rdTemplateCreate => 'Buat templat';

  @override
  String get rdDetails => 'Detail ibadah';

  @override
  String get rdTemplateEdit => 'Detail templat';

  @override
  String get rdSave => 'Simpan perubahan';

  @override
  String get rdStale => 'Data berubah. Buka lagi formulir ini.';

  @override
  String rdSaved(String name) {
    return '$name tersimpan';
  }

  @override
  String get rdSame => 'Nama dan tanggal rundown sudah dipakai. Ubah salah satunya.';

  @override
  String get rdSameTemplate => 'Nama templat sudah dipakai. Pilih nama lain.';

  @override
  String rdBothChanged(String field) {
    return '$field berubah. Nilai mana yang ingin disimpan?';
  }

  @override
  String get rdUseLatest => 'Pakai yang tersimpan';

  @override
  String get rdUseDraft => 'Pakai draf saya';

  @override
  String rdDurationGone(String name, String duration) {
    return 'Durasi $duration untuk “$name” tidak bisa disimpan. Kartu dihapus atau dikunci.';
  }

  @override
  String get rdSkipDuration => 'Abaikan durasi ini';

  @override
  String get rdOpenLive => 'Buka di Live';

  @override
  String get rdOpenSafe => 'Membuka rundown tidak mengubah tayangan. Tekan Spasi saat siap memulai.';

  @override
  String get rdNoCards => 'Tambahkan kartu di Edit sebelum mulai';

  @override
  String get rdNeedsContent => 'Isi kartu sebelum memulai tayangan';

  @override
  String get rdOpenCard => 'Buka kartu';

  @override
  String get rdInEdit => 'Edit rundown';

  @override
  String get rdFresh => 'Siapkan ibadah pertama';

  @override
  String get rdEmptyHint => 'Tambahkan lagu, teks, gambar, atau video di Edit';

  @override
  String get rdStartNew => 'Pilih Tambah rundown untuk memulai';

  @override
  String get rdNoSongs => 'Belum ada lagu';

  @override
  String get rdNoDecks => 'Belum ada presentasi';

  @override
  String get rdNoMatches => 'Tidak ada hasil. Coba kurangi kata.';

  @override
  String get rdChooseKind => 'Jenis isi';

  @override
  String get rdEditHint => 'Perubahan tersimpan di sini. Buka rundown ini di Live saat sudah siap.';

  @override
  String get rdOpenHint => 'Buka di Live tanpa menayangkan slide';

  @override
  String get rdReady => 'Siap dimulai';

  @override
  String rdDateLabel(String time) {
    return 'Mulai pukul $time';
  }

  @override
  String get rdPickRundown => 'Pilih rundown';

  @override
  String get segPausedOnCard => 'Musik dijeda pada kartu ini';

  @override
  String segTimedTarget(String name) {
    return 'Saat durasi habis, “$name” akan tayang';
  }

  @override
  String get layoutOpen => 'Atur tata letak kartu ini';

  @override
  String get layoutEditCard => 'Atur tata letak';

  @override
  String get layoutLoadingPresets => 'Memuat preset tampilan…';

  @override
  String get layoutPresetsFailed => 'Preset tampilan tidak dapat dimuat.';

  @override
  String get layoutLoadPresets => 'Muat ulang preset tampilan';

  @override
  String get layoutOnly => 'Hanya kartu ini yang berubah. Preset tetap sama.';

  @override
  String layoutSongScope(int count) {
    return 'Kartu ini berisi $count slide. Preset tetap sama.';
  }

  @override
  String layoutSongLive(int count) {
    return 'Kartu ini berisi $count slide. Setelah menyimpan, klik ulang slide Live atau lanjutkan.';
  }

  @override
  String get layoutCardLive =>
      'Kartu sedang tayang. Setelah disimpan, pilih ulang slide ini atau lanjut ke slide lain.';

  @override
  String get layoutMediaLive => 'Kartu sedang tayang. Setelah menyimpan, pilih ulang kartu ini di Live.';

  @override
  String get layoutSave => 'Simpan ke kartu';

  @override
  String get layoutUseDefault => 'Otomatis menurut jenis konten';

  @override
  String get layoutFailed => 'Tampilan perkiraan · Gambar booth tidak tersedia';

  @override
  String get layoutMissing => 'Booth tidak dapat membaca salah satu file.';

  @override
  String get layoutTextLarge => 'Teks perlu ruang lebih luas. Lebarkan kotak, bagi slide, atau perkecil huruf.';

  @override
  String layoutFontMissing(String font) {
    return '$font tidak tersedia. Layar memakai font pengganti.';
  }

  @override
  String get layoutCurrent => 'Batas slide terkunci sampai kartu lain tayang.';

  @override
  String get layoutStale => 'Kartu ini sudah berubah. Tutup editor lalu buka kembali kartunya.';

  @override
  String get layoutLayers => 'Lapisan dan visibilitas';

  @override
  String get layoutPosition => 'Posisi dan ukuran';

  @override
  String layoutCoordinates(int width, int height) {
    return 'Piksel tata letak · $width × $height';
  }

  @override
  String get layoutEffects => 'Efek teks';

  @override
  String get layoutOptions => 'Pilihan preset';

  @override
  String get layoutPickFont => 'Cari font';

  @override
  String get layoutNoFonts => 'Font tidak ditemukan';

  @override
  String get layoutWeight => 'Tebal';

  @override
  String get layoutItalic => 'Miring';

  @override
  String get layoutDivider => 'Batas slide';

  @override
  String layoutFirstWords(int slide) {
    return 'Awal slide $slide';
  }

  @override
  String get layoutBreakHint => 'Pilih kata pertama slide berikutnya. Panah memindahkan satu kata.';

  @override
  String get layoutSearchWord => 'Cari kata awal';

  @override
  String layoutPreviewFont(String font) {
    return 'Pratinjau font · $font';
  }

  @override
  String get layoutDivide => 'Pisahkan ayat';

  @override
  String get layoutMoreHere => 'Pindahkan satu kata ke slide ini';

  @override
  String get layoutLessHere => 'Pindahkan satu kata ke slide berikutnya';

  @override
  String get layoutReference => 'Rujukan ayat tetap ada di setiap slide';

  @override
  String get layoutBack => 'Kembali ke kartu';

  @override
  String get layoutBackLyrics => 'Kembali ke lirik';

  @override
  String get layoutBackLyricDraft => 'Kembali ke draf lirik';

  @override
  String get layoutBackSlides => 'Kembali ke slide';

  @override
  String get layoutReset => 'Pakai kotak teks asli';

  @override
  String get layoutRefresh => 'Coba lagi';

  @override
  String get layoutExample => 'Contoh slide';

  @override
  String get layoutExampleSong => 'Bernyanyilah seisi bumi';

  @override
  String get layoutDiscard => 'Buang perubahan tampilan?';

  @override
  String get layoutMyCard => 'Tampilan kartu ini';

  @override
  String get layoutShowSaved => 'Lihat tampilan tersimpan';

  @override
  String get layoutRedo => 'Ulangi perubahan';

  @override
  String get layoutKeep => 'Lanjut mengedit';

  @override
  String get layoutBackToRundown => 'Kembali ke rundown';

  @override
  String get layoutNotesNow => 'Catatan slide ini';

  @override
  String get layoutNotesNext => 'Catatan slide berikutnya';

  @override
  String get layoutSavedView => 'Tampilan tersimpan';

  @override
  String get layoutReturnDraft => 'Lihat perubahan';

  @override
  String get layoutAppearance => 'Latar dan transisi';

  @override
  String layoutMoveText(String word, int slide) {
    return 'Pindahkan “$word” ke slide $slide';
  }

  @override
  String get layoutWaitSave => 'Simpan hanya untuk kartu ini';

  @override
  String get layoutPresetDiscard => 'Buang perubahan preset yang belum disimpan?';

  @override
  String layoutDefaultName(String name) {
    return 'Otomatis · $name';
  }

  @override
  String get layoutPresetCopy => 'Duplikat preset';

  @override
  String get layoutPresetApply => 'Simpan preset';

  @override
  String get layoutPresetName => 'Nama preset';

  @override
  String get layoutPresetIntro => 'Pilih preset untuk diedit';

  @override
  String layoutEditPreset(String name) {
    return 'Edit preset “$name”';
  }

  @override
  String layoutScope(String name) {
    return 'Berlaku untuk semua kartu yang memakai $name';
  }

  @override
  String get layoutSwitch => 'Simpan atau buang perubahan Anda dahulu';

  @override
  String get layoutPresetDuplicate => 'Buat salinan';

  @override
  String get layoutPresetDuplicateName => 'Nama salinan';

  @override
  String get layoutEditName => 'Ganti nama preset';

  @override
  String get layoutNameLimit => 'Gunakan 1 hingga 64 karakter';

  @override
  String layoutPictureTitle(String screen) {
    return 'Gambar di $screen';
  }

  @override
  String layoutCopy(String screen) {
    return 'Salin ke $screen';
  }

  @override
  String layoutCopied(String screen) {
    return 'Tata letak disalin ke $screen';
  }

  @override
  String get layoutCopyExplain => 'Tata letak dan latar akan diganti. Anda bisa mengurungkannya.';

  @override
  String layoutResetOne(String screen) {
    return 'Pulihkan tata letak tersimpan di $screen';
  }

  @override
  String get layoutCenterBox => 'Tengahkan di layar';

  @override
  String get layoutFitWhole => 'Tampilkan utuh';

  @override
  String get layoutFillFrame => 'Penuhi layar';

  @override
  String get layoutKeepRatio => 'Pertahankan proporsi';

  @override
  String get layoutUseContent => 'Ikuti kartu dan segmen';

  @override
  String get layoutUseClear => 'Transparan';

  @override
  String get layoutUseSolid => 'Warna polos';

  @override
  String get layoutUseBlack => 'Hitam';

  @override
  String get layoutResetFrame => 'Ikuti ukuran dari kartu';

  @override
  String layoutHidden(String screen) {
    return 'Slide disembunyikan di $screen';
  }

  @override
  String get previewMask => 'Masker LED di pratinjau';

  @override
  String get sharedBackdrop => 'Latar bersama';

  @override
  String get speakerMonitor => 'Monitor pembicara';

  @override
  String get speakerMonitorOn =>
      'Slide aktif tampil besar. Slide berikutnya dan timer Stage tetap terlihat. Matikan untuk kembali ke tata letak Anda.';

  @override
  String get speakerMonitorOff => 'Aktifkan untuk memperbesar slide dan timer Stage. Tata letak Anda tetap tersimpan.';

  @override
  String get otherStageLayouts => 'Tata letak lain';

  @override
  String get layoutShowContent => 'Tampilkan slide';

  @override
  String get layoutMediaOn => 'Ukuran gambar';

  @override
  String get layoutArtSearch => 'Cari gambar dan video';

  @override
  String get layoutNoArt => 'Tidak ada file yang cocok';

  @override
  String get layoutFontForAll => 'Pakai font ini untuk semua teks di layar ini';

  @override
  String get layoutVisible => 'Logo dan grafis';

  @override
  String get layoutReplacePreset => 'Ganti tata letak kartu ini?';

  @override
  String layoutReplaceWith(String name) {
    return 'Pakai preset “$name”';
  }

  @override
  String get layoutRemovePreset => 'Lepas preset';

  @override
  String get layoutBoxFull => 'Layar penuh';

  @override
  String get layoutBoxLow => 'Bagian bawah';

  @override
  String get layoutBoxHigh => 'Bagian atas';

  @override
  String get layoutArrange => 'Susun teks';

  @override
  String get layoutScreenBackdrop => 'Latar';

  @override
  String get layoutKeepCard => 'Pertahankan tampilan kartu';

  @override
  String get layoutPictureMarginsHint => 'Atur jarak panduan dari setiap tepi layar dalam persen.';

  @override
  String get layoutMarginsHint => 'Atur jarak dari tiap tepi dalam persen. Teks di luar garis bisa terpotong.';

  @override
  String get layoutMinType => 'Batasi pengecilan teks';

  @override
  String get layoutMinPercent => 'Ukuran minimum';

  @override
  String layoutMinHint(int n) {
    return 'Ukuran huruf tetap minimal $n% dari ukuran awal';
  }

  @override
  String get layoutDefaultMargins => 'Kembalikan batas ke 5%';

  @override
  String get layoutFitScreens => 'Sesuaikan jumlah slide';

  @override
  String get layoutFitting => 'Memeriksa teks di tiap layar…';

  @override
  String get layoutFitOne => 'Ayat muat dalam satu slide';

  @override
  String layoutFitChange(int n) {
    return 'Ayat muat dalam $n slide. Periksa batas slide di panel kanan.';
  }

  @override
  String layoutFitManual(String screens) {
    return 'Perbesar kotak teks di $screens, lalu coba lagi.';
  }

  @override
  String get layoutFitFailed => 'Ayat belum bisa diperiksa. Coba lagi atau pilih jumlah slide.';

  @override
  String get layoutCopyTextStyle => 'Salin gaya teks';

  @override
  String get layoutPasteTextStyle => 'Tempel gaya teks';

  @override
  String get layoutStyleStored => 'Gaya teks disalin. Pilih kotak teks lain lalu pilih Tempel gaya teks.';

  @override
  String planFindFloor(int n, String screen) {
    return 'Teks tidak muat pada ukuran $n% di $screen. Bagi slide atau perbesar kotak teks.';
  }

  @override
  String get layoutCompareScreens => 'Bandingkan perubahan';

  @override
  String get layoutEndCompare => 'Tutup perbandingan';

  @override
  String get layoutPrevious => 'Versi sebelumnya';

  @override
  String get layoutEmptyHistory =>
      'Belum ada versi lama. Saat Anda menyimpan perubahan, versi sebelumnya akan muncul di sini.';

  @override
  String get layoutHistoryHint => 'Periksa tiap layar. Buka versi ini di editor untuk memulihkannya.';

  @override
  String get layoutReadFailed => 'Versi sebelumnya tidak dapat dimuat. Coba lagi.';

  @override
  String layoutVersionLabel(String date) {
    return 'Diganti $date';
  }

  @override
  String get layoutVersionDraft => 'Buka di editor';

  @override
  String get layoutRestored => 'Versi lama terbuka di editor. Simpan untuk memakainya.';

  @override
  String get layoutIncompatible => 'Susunan layar preset berubah. Tutup lalu buka kembali editor.';

  @override
  String get layoutCopyOther => 'Salin ke layar lain';

  @override
  String get layoutCardDwell => 'Pergantian gambar';

  @override
  String get layoutMediaTrim => 'Atur pemutaran';

  @override
  String get layoutSourcePreview => 'File asli';

  @override
  String get outputPreviousSlide => 'Slide sebelumnya';

  @override
  String get outputNextSlide => 'Slide berikutnya';

  @override
  String bibleAfterCard(String card) {
    return 'Setelah “$card”';
  }

  @override
  String get bibleSearchExample => 'Coba “Yohanes 3:16” atau “kasih”';

  @override
  String get bibleNoMatch => 'Ayat tidak ditemukan. Periksa rujukan atau kurangi kata.';

  @override
  String biblePreviewHere(String screen) {
    return 'Lihat di $screen';
  }

  @override
  String get bibleSearchMissing => 'Pilih rundown dulu';

  @override
  String get biblePreviewReading => 'Menyiapkan slide…';

  @override
  String get bibleSeeResults => 'Kembali ke hasil';

  @override
  String get layoutPickTranslation => 'Cari terjemahan';

  @override
  String get layoutChooseSlide => 'Pilih slide untuk dilihat';

  @override
  String get layoutSlideSearch => 'Cari nomor, bagian, atau teks';

  @override
  String get outputDestinations => 'Layar keluaran';

  @override
  String get outputRoom => 'Layar jemaat';

  @override
  String get outputStream => 'Broadcast';

  @override
  String get outputAlpha => 'Layar transparan';

  @override
  String get outputStage => 'Stage';

  @override
  String get outputLayers => 'Elemen';

  @override
  String get outputAddLayer => 'Tambah elemen';

  @override
  String outputLayerSettings(String name) {
    return 'Atur posisi $name';
  }

  @override
  String outputHide(String name) {
    return 'Sembunyikan $name';
  }

  @override
  String outputShow(String name) {
    return 'Tampilkan $name';
  }

  @override
  String get outputLock => 'Kunci posisi dan ukuran';

  @override
  String get outputUnlock => 'Buka kunci posisi dan ukuran';

  @override
  String get outputCopyLayer => 'Duplikat elemen';

  @override
  String get outputDeleteLayer => 'Hapus elemen';

  @override
  String outputLayerHidden(String screen) {
    return 'Elemen disembunyikan di $screen';
  }

  @override
  String get outputBackLayout => 'Tata letak layar';

  @override
  String get outputLayout => 'Tata letak';

  @override
  String get outputStageLayout => 'Tata letak Stage';

  @override
  String get outputStageNotes => 'Teks dan catatan';

  @override
  String get outputStagePair => 'Kini dan berikutnya';

  @override
  String get outputStagePreview => 'Pratinjau slide';

  @override
  String get outputStageTime => 'Teks dan waktu';

  @override
  String get outputStageMirror => 'Tampilan layar jemaat';

  @override
  String get outputStageSong => 'Bagian lagu';

  @override
  String get outputStageSection => 'Bagian lagu saat ini';

  @override
  String get outputStageNextSection => 'Bagian lagu berikutnya';

  @override
  String get outputStageTitle => 'Judul kartu';

  @override
  String get outputTryClock => 'Lihat contoh 15:00';

  @override
  String get outputClockExample => 'Contoh 15:00 · Hanya di editor';

  @override
  String get outputEnableClock => 'Untuk menayangkan hitung mundur, aktifkan di “Musik, latar & hitung mundur”';

  @override
  String get outputStageCountdown => 'Hitung mundur segmen';

  @override
  String get outputStageVideoLeft => 'Sisa waktu video';

  @override
  String get outputStageContent => 'Slide';

  @override
  String get outputStageCues => 'Catatan dan arahan';

  @override
  String get outputStageTimeList => 'Jam dan timer';

  @override
  String get outputStageScreens => 'Tayangan layar lain';

  @override
  String outputStageOn(String screen) {
    return 'Hanya $screen yang berubah';
  }

  @override
  String get outputStageEmpty => 'Pilih tata letak atau tambahkan elemen';

  @override
  String outputOverlap(String name) {
    return 'Kotak teks bertumpuk dengan “$name”. Geser atau ubah ukurannya.';
  }

  @override
  String get outputStageUnavailable => 'Kosong hingga konten tersedia';

  @override
  String get outputDynamic => 'Tampilkan';

  @override
  String get outputDefaultSong => 'Bait 1';

  @override
  String get outputDefaultChorus => 'Refrain';

  @override
  String get outputDefaultLine => 'Bersama kita nyanyikan pujian';

  @override
  String get outputExampleTitle => 'Ibadah Minggu';

  @override
  String get outputExampleNotes => 'Ajak jemaat berdiri.';

  @override
  String get outputLocked => 'Posisi dan ukuran dikunci';

  @override
  String get editVerseLayout => 'Atur ayat';

  @override
  String get outputSelectTip => 'Seret untuk mengatur urutan. Elemen teratas tampil paling depan.';

  @override
  String get outputMainText => 'Teks slide';

  @override
  String get outputPicture => 'Gambar atau video';

  @override
  String get outputWidth => 'Lebar';

  @override
  String get outputHeight => 'Tinggi';

  @override
  String get outputLeft => 'Dari kiri';

  @override
  String get outputTop => 'Dari atas';

  @override
  String get outputBackground => 'Latar layar';

  @override
  String get outputContrast => 'Keterbacaan teks';

  @override
  String get outputSafe => 'Tampilkan batas aman';

  @override
  String get outputHideSafe => 'Sembunyikan batas aman';

  @override
  String get outputUnconfirmed => 'Penyimpanan belum terkonfirmasi. Periksa koneksi lalu coba simpan lagi draf ini.';

  @override
  String get outputPresetConflict => 'Preset ini berubah di tempat lain. Buka kembali untuk melihat perubahannya.';

  @override
  String get outputResetScreen => 'Pulihkan tata letak tersimpan';

  @override
  String get outputLayoutReplace => 'Tata letak baru menggantikan yang sekarang.';

  @override
  String get outputRestoreSaved => 'Tinjau tata letak sebelumnya';

  @override
  String get outputRestoredDraft => 'Periksa tata letak sebelumnya. Simpan preset untuk memulihkannya.';

  @override
  String get outputLoadLatest => 'Buang perubahan dan muat ulang';

  @override
  String outputSaved(String name) {
    return 'Preset “$name” tersimpan';
  }

  @override
  String get outputOverview => 'Semua layar';

  @override
  String get outputOverviewHint => 'Pilih layar untuk diedit. Live tetap sama.';

  @override
  String get outputLoading => 'Memuat pratinjau…';

  @override
  String outputFontSubstitution(String font) {
    return 'Font tidak tersedia · $font';
  }

  @override
  String get outputHiddenSlide => 'Slide disembunyikan';

  @override
  String outputBackTo(String screen) {
    return 'Kembali ke $screen';
  }

  @override
  String get outputShowProgram => 'Pratinjau';

  @override
  String get outputBackToEditor => 'Kembali ke editor';

  @override
  String get graphicHide => 'Sembunyikan grafis ini';

  @override
  String get outputCustomColour => 'Warna lain';

  @override
  String get outputColourHelp => 'Masukkan kode warna seperti #224466';

  @override
  String get outputHue => 'Rona warna';

  @override
  String get outputSaturation => 'Saturasi';

  @override
  String get outputBrightness => 'Kecerahan';

  @override
  String get outputShadow => 'Bayangan teks';

  @override
  String get outputShadowBlur => 'Keburaman';

  @override
  String get outputShadowX => 'Geser horizontal';

  @override
  String get outputShadowY => 'Geser vertikal';

  @override
  String get outputAssetGroup => 'Gambar dan bentuk';

  @override
  String get outputChooseImage => 'Pilih gambar';

  @override
  String get outputBrowseFile => 'Pilih file lokal';

  @override
  String get outputFindImage => 'Cari gambar';

  @override
  String get outputEmptyImage => 'Belum ada gambar di pustaka media';

  @override
  String get outputNoImageMatch => 'Tidak ada gambar yang cocok';

  @override
  String get outputSelectToReplace => 'Pilih gambar pengganti';

  @override
  String get outputChooseBackdrop => 'Pilih gambar atau video…';

  @override
  String get outputCommonSettings => 'Semua output kecuali Stage';

  @override
  String get outputShowProps => 'Pertahankan grafis saat slide berganti';

  @override
  String get outputStagePictureHelp => 'Gambar ini tetap tampil di Stage selama preset aktif';

  @override
  String get outputShapeFill => 'Warna isi';

  @override
  String get outputMediaExample => 'Coba dengan gambar atau video';

  @override
  String get outputSampleCard => 'Coba dengan kartu';

  @override
  String get outputSampleFromLibrary => 'Cari kartu';

  @override
  String get outputExampleOnly => 'Hanya untuk pratinjau editor';

  @override
  String get outputUseSegmentLogo => 'Izinkan logo segmen';

  @override
  String get outputUseSegmentCountdown => 'Izinkan hitung mundur segmen';

  @override
  String get outputSegmentExplain => 'Atur logo dan hitung mundur di “Musik, latar & hitung mundur”';

  @override
  String get segExcludedByLayout => 'Layout kartu menyembunyikan lapisan ini. Ubah layout untuk menampilkannya.';

  @override
  String get segOverlayFont =>
      'Font hitung mundur tidak tersedia di booth. Pilih font lain di Hitung mundur, bagian Gaya teks.';

  @override
  String get outputPlace => 'Posisikan di layar';

  @override
  String get placeTopLeft => 'Pindah ke kiri atas';

  @override
  String get placeTopCentre => 'Pindah ke tengah atas';

  @override
  String get placeTopRight => 'Pindah ke kanan atas';

  @override
  String get placeMidLeft => 'Pindah ke kiri tengah';

  @override
  String get placeMidRight => 'Pindah ke kanan tengah';

  @override
  String get placeBottomLeft => 'Pindah ke kiri bawah';

  @override
  String get placeBottomCentre => 'Pindah ke tengah bawah';

  @override
  String get placeBottomRight => 'Pindah ke kanan bawah';

  @override
  String get clipDiscardPrompt => 'Buang perubahan pemutaran?';

  @override
  String get clipDiscardBody => 'Kartu ini tetap memakai pengaturan yang tersimpan';

  @override
  String get practiceLesson => 'Materi latihan';

  @override
  String get practiceAgain => 'Ulangi latihan ini';

  @override
  String get practiceNext => 'Latihan berikutnya';

  @override
  String get practiceSongs => 'Mulai lagu dan ulangi chorus';

  @override
  String get practiceVerse => 'Sisipkan ayat Alkitab';

  @override
  String get practiceFile => 'Temukan gambar yang hilang';

  @override
  String get practiceLayout => 'Kembalikan lirik ke tengah';

  @override
  String get practiceRestart => 'Mulai ibadah kedua';

  @override
  String get practiceVerseHint => 'Cari Yohanes 11:35. Tekan Enter untuk menyisipkan ayat.';

  @override
  String get practiceVerseReady => 'Ayat sudah siap. Tekan Spasi untuk menayangkannya.';

  @override
  String get practiceVerseShown => 'Yohanes 11:35 tampil di layar latihan';

  @override
  String get practiceFileHint => 'Pilih Temukan file untuk mengganti gambar yang hilang';

  @override
  String get practiceFileUse => 'Pakai Welcome.png';

  @override
  String get practiceFileSample => 'File ini ada di folder latihan. Hanya kartu ini yang akan berubah.';

  @override
  String get practiceFileDone => 'Gambar latihan siap. Rundown lulus pemeriksaan.';

  @override
  String get practiceLayoutHint => 'Seret lirik ke tengah atau pilih Posisikan di layar';

  @override
  String get practiceLayoutReady => 'Pilih Terapkan untuk menyimpan posisi baru';

  @override
  String get practiceLayoutDone => 'Lirik berada di tengah layar latihan';

  @override
  String get practiceRestartHint => 'Kosongkan layar dengan F1';

  @override
  String get practiceResetHint => 'Pilih Mulai lagi untuk mengulang rundown dari awal';

  @override
  String get practiceResetReady => 'Lagu pertama siap. Tekan Spasi untuk memulai ibadah kedua.';

  @override
  String get practiceRestartDone => 'Ibadah kedua dimulai dari slide pertama';

  @override
  String get practiceBoothLive => 'Booth mulai menayangkan ibadah. Latihan dihentikan.';

  @override
  String get practiceSearchHelp => 'Pencarian latihan berisi Yohanes 11:35';

  @override
  String get practiceDisplay => 'Layar latihan';

  @override
  String get practiceClosing => 'Lagu penutup';

  @override
  String get practiceOpening => 'Lagu pembuka';

  @override
  String get practiceStage => 'Langkah berikutnya';

  @override
  String get rdNextDay => 'Ibadah selesai pada hari berikutnya. Periksa jam mulai dan selesai sebelum menyimpan.';

  @override
  String rdDuration(String length) {
    return 'Durasi ibadah · $length';
  }

  @override
  String rdHours(String value) {
    return '$value jam';
  }

  @override
  String rdMinutes(String value) {
    return '$value menit';
  }

  @override
  String get segServiceStart => 'Ikuti jam mulai ibadah';

  @override
  String get segServiceClock => 'Jam mulai ibadah (jam:menit)';

  @override
  String get segServiceHelp => 'Jika jadwal ibadah berubah, hitung mundur ini ikut berubah';

  @override
  String get segServiceUpdate => 'Menyimpan juga mengubah jam mulai ibadah ini';

  @override
  String get segTemplateClock => 'Setiap ibadah mengikuti jam mulainya sendiri. Pratinjau memakai durasi contoh.';

  @override
  String get segClockNeeded => 'Isi jam mulai ibadah agar hitung mundur ini tampil';

  @override
  String get segClockMissing => 'Jam mulai belum diisi';

  @override
  String get rdUnscheduled => 'Hitung mundur yang mengikuti jadwal tidak tampil sampai jam mulai diisi';

  @override
  String get segClockChanged =>
      'Jam mulai ibadah berubah. Buka kembali “Musik, latar & hitung mundur” untuk melihat jam terbaru.';

  @override
  String healthOutputVideo(String name) {
    return 'Gambar bisa tersendat di $name';
  }

  @override
  String healthOutputVideoEffect(String percent) {
    return 'Dalam 20 detik terakhir, myPresenter melewatkan hingga $percent% frame per layar.';
  }

  @override
  String get healthOutputVideoSteps =>
      'Periksa gambar di layar tujuan.\nTutup aplikasi yang tidak diperlukan untuk ibadah.\nPeriksa kembali setelah 20 detik.';

  @override
  String get healthOutputVideoHint => 'Gambar bisa tersendat. Buka Kesiapan untuk melihat rinciannya.';

  @override
  String receiverVideoLoss(String percent) {
    return 'Frame terlewat · $percent%';
  }

  @override
  String healthOutputGap(String name) {
    return 'Audio terputus di $name';
  }

  @override
  String healthOutputGapEffect(String ms) {
    return 'Pengirim melewatkan audio hingga $ms ms.';
  }

  @override
  String get healthOutputGapSteps =>
      'Periksa suara di penerima.\nJika suara terputus lagi, tutup aplikasi yang tidak dipakai saat ibadah.\nPeringatan hilang setelah 1 menit tanpa gangguan baru.';

  @override
  String get healthOutputGapHint => 'Audio sempat terputus. Buka Kesiapan untuk melihat rinciannya.';

  @override
  String get receiverPanel => 'Penerima tayangan';

  @override
  String receiverCheck(String name) {
    return 'Periksa penerima $name';
  }

  @override
  String get receiverMissingHelp => 'Nyalakan vMix, atau pilih sumber ini di TV. Layar cadangan boleh dibiarkan.';

  @override
  String receiverGap(String ms) {
    return 'Audio terputus · $ms ms';
  }

  @override
  String get receiverLive => 'Tayang di penerima';

  @override
  String get receiverPreview => 'Pratinjau di penerima';

  @override
  String get planCheckAtBooth =>
      'Periksa rundown di komputer booth. Booth ini belum mendukung pemeriksaan lewat browser.';

  @override
  String get planCheckMonitor => 'Untuk memeriksa rundown, minta bantuan operator booth atau ambil kendali browser.';

  @override
  String get planCheckFilesLive => 'Periksa file';

  @override
  String get planCheckWaitLive => 'Saat tayang, pemeriksaan hanya mencakup file dan pustaka';

  @override
  String get planCheckAfterLive => 'File sudah diperiksa. Hanya tampilan slide yang menunggu tayangan selesai.';

  @override
  String get planRecheckFiles => 'Periksa ulang file';

  @override
  String get readySlidesPending => 'Tampilan slide belum diperiksa';

  @override
  String clipSeconds(String time) {
    return '$time detik';
  }

  @override
  String liveScreenHide(String screen) {
    return 'Sembunyikan tayangan di $screen';
  }

  @override
  String liveScreenShow(String screen) {
    return 'Tampilkan kembali tayangan di $screen';
  }

  @override
  String get livePictureOnly => 'Audio tetap berjalan';

  @override
  String get libraryMotionPreview => 'Putar pratinjau';

  @override
  String get librarySeekHint => 'Pilih posisi untuk melihat adegan. Tekan Spasi untuk memutar atau menjeda.';

  @override
  String get lyricScopeWordsHint => 'Cocokkan lirik dengan referensi yang tersedia';

  @override
  String get lyricScopeSlidesHint => 'Usulkan slide baru jika lirik tidak muat';

  @override
  String get bibleSearch => 'Cari Alkitab';

  @override
  String get bibleSearchHint => 'Rujukan atau teks ayat';

  @override
  String get biblePreview => 'Lihat slide';

  @override
  String get bibleSearchResults => 'Hasil';

  @override
  String get bibleSplitAcross => 'Bagi menjadi slide';

  @override
  String get rundownText => 'Teks';

  @override
  String get rundownTextHint => 'Ketik atau tempel teks';

  @override
  String get libraryLiturgy => 'Liturgi';

  @override
  String get lyricLanguages => 'Bahasa lirik';

  @override
  String get lyricAddTranslation => 'Tambah terjemahan';

  @override
  String get lyricTranslate => 'Terjemahan';

  @override
  String get lyricLead => 'Utama';

  @override
  String get lyricTranslationPlace => 'Letak terjemahan';

  @override
  String get lyricBelow => 'Di bawah';

  @override
  String get lyricAbove => 'Di atas';

  @override
  String get lyricSung => 'Bahasa yang dinyanyikan';

  @override
  String get lyricFormat => 'Format';

  @override
  String get lyricSingle => 'Satu bahasa';

  @override
  String get lyricMulti => 'Multibahasa';

  @override
  String get lyricMultiExample => 'Contoh multibahasa';

  @override
  String lyricExamplePairs(int count) {
    return '$count pasangan';
  }

  @override
  String get lyricFindGap => 'Ke baris kosong';

  @override
  String get lyricTwoScreens => 'Kembali ke dua layar';

  @override
  String get lyricEnlarge => 'Perbesar satu layar';

  @override
  String get lyricSaveUnconfirmed =>
      'Booth belum mengonfirmasi lirik. Simpan lagi draf yang terbuka untuk memeriksa hasilnya.';

  @override
  String get lyricDiscardTitle => 'Buang draf lirik?';

  @override
  String get lyricDiscardBody =>
      'Perubahan lirik yang belum Anda simpan akan hilang. Tata letak yang sudah Anda simpan tetap berlaku.';

  @override
  String get lyricDiscard => 'Buang draf lirik';

  @override
  String get lyricStyleHelp => 'Perubahan lirik berlaku untuk semua kartu yang memakai lagu ini';

  @override
  String get lyricMoreLang => 'Tambah bahasa';

  @override
  String get lyricPasteColumn => 'Tempel lirik';

  @override
  String get lyricLinesHelp =>
      'Tempel satu baris untuk setiap baris lirik. Baris kosong dan judul bait dalam tanda siku dilewati.';

  @override
  String get lyricPaired => 'Semua baris berpasangan';

  @override
  String lyricRemaining(int count) {
    return '$count baris belum lengkap';
  }

  @override
  String lyricField(String name, int line) {
    return '$name baris $line';
  }

  @override
  String lyricLineCount(int total, int lines) {
    return '$total dari $lines baris';
  }

  @override
  String get lyricCheckLanguage => 'Pilih bahasa kolom ini';

  @override
  String lyricDetected(String name) {
    return 'Terdeteksi · $name';
  }

  @override
  String songLanguage(String code) {
    String _temp0 = intl.Intl.selectLogic(code, {
      'id': 'Indonesia',
      'en': 'Inggris',
      'zh': 'Mandarin',
      'af': 'Afrikaans',
      'bbc': 'Batak Toba',
      'ceb': 'Cebuano',
      'cs': 'Ceko',
      'da': 'Denmark',
      'de': 'Jerman',
      'es': 'Spanyol',
      'fi': 'Finlandia',
      'fil': 'Filipina',
      'fr': 'Prancis',
      'hi': 'Hindi',
      'hu': 'Hungaria',
      'it': 'Italia',
      'ja': 'Jepang',
      'jv': 'Jawa',
      'ko': 'Korea',
      'la': 'Latin',
      'ms': 'Melayu',
      'nia': 'Nias',
      'nl': 'Belanda',
      'no': 'Norwegia',
      'pl': 'Polandia',
      'pt': 'Portugis',
      'ro': 'Rumania',
      'ru': 'Rusia',
      'su': 'Sunda',
      'sv': 'Swedia',
      'sw': 'Swahili',
      'ta': 'Tamil',
      'th': 'Thai',
      'uk': 'Ukraina',
      'vi': 'Vietnam',
      'yo': 'Yoruba',
      'zu': 'Zulu',
      'other': '$code',
    });
    return '$_temp0';
  }

  @override
  String get lyricNoSave => 'Simpan setelah lagu selesai tayang';

  @override
  String get lyricKeepPages => 'Ikuti slide lagu';

  @override
  String get lyricOnePair => '1 pasangan per slide';

  @override
  String get lyricTwoPairs => 'Maks. 2 pasangan per slide';

  @override
  String lyricSourcePage(int n) {
    return 'Slide lirik $n';
  }

  @override
  String get lyricPaging => 'Pembagian slide';

  @override
  String lyricRemoveTitle(String name) {
    return 'Hapus kolom “$name”?';
  }

  @override
  String get lyricRemoveDetails => 'Semua slide akan memakai bahasa yang tersisa setelah Anda menyimpan';

  @override
  String get lyricRemove => 'Hapus bahasa';

  @override
  String lyricCardPages(int source, int count) {
    return 'Semua layar · $source slide lirik · $count slide di kartu ini';
  }

  @override
  String lyricShared(int count) {
    return 'Berlaku untuk semua layar · $count slide';
  }

  @override
  String get lyricFitBox => 'Huruf mengecil agar muat. Tambah tinggi kotak untuk memperbesar huruf.';

  @override
  String get lyricWrongLanguage => 'Bahasa ini sudah digunakan di kolom lain.';

  @override
  String get planSung => 'Bahasa yang dinyanyikan';

  @override
  String get valueNone => 'Belum dipilih';

  @override
  String get planSungTip =>
      'Bahasa yang dinyanyikan. Pilihan tersimpan di kartu ini. Bahasa lirik di layar tetap sama. Pilih lagi untuk mengganti bahasa.';

  @override
  String get planLanguageCheck => 'Bahasa utama di layar berbeda. Periksa lirik.';

  @override
  String get planReading => 'Naskah liturgi';

  @override
  String get planPrepareReading => 'Siapkan slide';

  @override
  String get planUseReading => 'Simpan ke kartu';

  @override
  String get planReadingChanged => 'Naskah atau kartu berubah. Periksa naskah terbaru dari myPlan.';

  @override
  String get readingEdit => 'Ubah liturgi';

  @override
  String get readingSplit => 'Bagi untuk Broadcast';

  @override
  String get readingOutput => 'Output Broadcast';

  @override
  String get readingHint => 'Enter memulai baris. Baris kosong atau pergantian peran memulai slide layar jemaat.';

  @override
  String readingPage(int page) {
    return 'Slide layar jemaat $page';
  }

  @override
  String readingPart(int part, int count) {
    return 'Penggalan $part dari $count';
  }

  @override
  String readingParts(int count) {
    return '$count penggalan';
  }

  @override
  String readingPosition(int page, int part, int count) {
    return 'Slide $page · Penggalan $part/$count';
  }

  @override
  String readingKeep(int page) {
    return 'Layar jemaat tetap di slide $page';
  }

  @override
  String get readingChange => 'Kedua layar berganti';

  @override
  String readingSummary(int pages, int parts) {
    return '$pages slide layar jemaat · $parts penggalan';
  }

  @override
  String readingPreviewPart(int part) {
    return 'Lihat penggalan $part';
  }

  @override
  String get readingNoTarget => 'Pilih output Broadcast yang tersedia';

  @override
  String get readingUnavailable => 'Tambahkan Broadcast di Output untuk membagi bacaan';

  @override
  String get readingLocked => 'Simpan perubahan setelah liturgi ini selesai tayang';

  @override
  String get readingEnd => 'Batas slide layar jemaat';

  @override
  String get readingTip => 'Pilih jumlah baris tiap penggalan. Sisanya tetap di slide yang sama.';

  @override
  String get readingOneLine => 'Tekan Enter di teks untuk memulai baris baru';

  @override
  String get readingEditLine => 'Ke teks slide';

  @override
  String get readingNextPart => 'Penggalan berikutnya';

  @override
  String get readingPreviousPart => 'Penggalan sebelumnya';

  @override
  String get readingStart => 'Ketik atau tempel naskah untuk melihat penggalan';

  @override
  String get readingSubtitle => 'Saat Live, Spasi maju satu penggalan';

  @override
  String get readingMissing => 'Output Broadcast tidak tersedia. Periksa Output.';

  @override
  String readingLines(int count) {
    return '$count baris';
  }

  @override
  String get readingPartsTab => 'Penggalan Broadcast';

  @override
  String get readingNext => 'Berikutnya';

  @override
  String get readingFinish => 'Akhir bacaan';

  @override
  String readingCount(int page, int part) {
    return 'Jumlah baris penggalan $page.$part';
  }

  @override
  String get readingStep => 'Spasi · Penggalan berikutnya';

  @override
  String get liturgyNew => 'Buat liturgi';

  @override
  String get liturgyTitle => 'Judul';

  @override
  String get liturgyText => 'Teks liturgi';

  @override
  String get liturgyPaste => 'Tempel pengakuan iman, doa, atau bacaan bertanggapan';

  @override
  String get liturgyBreakHint =>
      'Awali tiap bagian dengan Pemimpin:, Jemaat:, atau Bersama:. Sisipkan baris kosong untuk slide baru.';

  @override
  String get liturgyEmpty => 'Tambahkan pengakuan iman, doa, atau bacaan bersahutan';

  @override
  String get liturgyNoMatch => 'Liturgi tidak ditemukan';

  @override
  String get liturgySave => 'Simpan ke pustaka';

  @override
  String get planAttachmentAtReference => 'Sisipkan di posisi yang diminta';

  @override
  String get planAttachmentLockedPosition => 'Posisi dikunci templat. Pilih posisi lain.';

  @override
  String get planAttachmentSlideUnavailable => 'Slide tidak tersedia. Pilih slide lain di rujukan.';

  @override
  String get planAttachmentSlideOnAir =>
      'Presentasi ini masih dipilih di Live. Pindah ke kartu lain di Live sebelum menyisipkan lampiran.';

  @override
  String get planAttachmentUse => 'Gunakan di kartu';

  @override
  String get planAttachmentAfter => 'Sisipkan setelah kartu';

  @override
  String get planAttachmentPlaced => 'Lampiran ditambahkan';

  @override
  String get planPlacementLabel => 'Posisi';

  @override
  String get planPlacementBefore => 'Sebelum';

  @override
  String get planPlacementAfter => 'Sesudah';

  @override
  String planPlacementReference(String position, String item, String slide) {
    return '$position $item$slide';
  }

  @override
  String get planPlacementMissing => 'Rujukan posisi tidak ditemukan.';

  @override
  String get planPlacementOpen => 'Buka rujukan';

  @override
  String get planAttachmentCardChanged => 'Kartu berubah. Buka lagi untuk menambah file.';

  @override
  String get cardPresetSaved => 'Tampilan tersimpan';

  @override
  String get cardDisplayNext => 'Tampil mulai slide berikutnya.';

  @override
  String get mediaDisplayNext => 'Tersimpan. Pilih ulang kartu media ini di Live.';

  @override
  String get cardPresetOnReturn => 'Tersimpan. Berlaku saat kartu tayang kembali.';

  @override
  String get cardSelect => 'Pilih kartu';

  @override
  String get cardEndSelection => 'Selesai memilih kartu';

  @override
  String get cardSelectHint => 'Pilih kartu. Shift+klik memilih rentang kartu.';

  @override
  String get cardSelectAll => 'Pilih semua';

  @override
  String get selectAllSlides => 'Pilih semua slide';

  @override
  String get selectSlide => 'Pilih slide';

  @override
  String get deselectSlide => 'Batalkan pilihan slide';

  @override
  String get copySlideText => 'Salin teks slide';

  @override
  String get slidesCopied => 'Teks tersalin';

  @override
  String get slidesCopyFailed => 'Teks tidak dapat disalin. Coba lagi.';

  @override
  String get cueForNext => 'Siapkan slide ini';

  @override
  String get expandSegment => 'Buka daftar kartu';

  @override
  String get collapseSegment => 'Tutup daftar kartu';

  @override
  String get copyContentText => 'Salin teks';

  @override
  String get editStageMessage => 'Edit pesan sebelum mengirim';

  @override
  String get selectSameKind => 'Pilih kartu sejenis';

  @override
  String get selectCard => 'Pilih kartu';

  @override
  String get deselectCard => 'Batalkan pilihan kartu';

  @override
  String get openDetails => 'Lihat detail';

  @override
  String slidesSelected(int n) {
    return '$n slide dipilih';
  }

  @override
  String get cardSelectNone => 'Batal pilih semua';

  @override
  String get cardMove => 'Pindah ke segmen';

  @override
  String get cardMoveChoose => 'Pilih segmen';

  @override
  String cardMoveNamed(String name) {
    return 'Pindahkan “$name” ke segmen';
  }

  @override
  String get cardMoveHint => 'Pindahkan kartu terpilih ke akhir segmen';

  @override
  String cardMoved(String name) {
    return 'Kartu dipindahkan ke $name';
  }

  @override
  String cardMoveToTip(String name) {
    return 'Pindahkan ke “$name”. Menaruh kartu di akhir segmen itu. Urungkan mengembalikannya.';
  }

  @override
  String get cardDisplayPartial => 'Hanya slide, gambar, dan video yang akan berubah';

  @override
  String get cardDisplayNone => 'Pilih kartu berisi slide, gambar, atau video';

  @override
  String cardCopyFrom(String title) {
    return 'Salin tata letak dari $title';
  }

  @override
  String get cardCopyChoose => 'Salin tata letak kartu…';

  @override
  String cardCopyScope(String title) {
    return 'Tata letak “$title” akan menggantikan tata letak kartu lain yang dipilih. Konten dan pengaturan pemutaran tetap sama.';
  }

  @override
  String get cardCopyUse => 'Salin tata letak';

  @override
  String cardBatchTitle(int count) {
    return 'Ubah tampilan $count kartu?';
  }

  @override
  String cardBatchReset(int count) {
    return 'Tata letak khusus pada $count kartu akan diganti';
  }

  @override
  String cardBatchSaved(int count) {
    return 'Tampilan $count kartu tersimpan';
  }

  @override
  String cardSelectedCount(int n) {
    return '$n kartu dipilih';
  }

  @override
  String get cardMixedPresets => 'Tampilan berbeda';

  @override
  String get cardNoPreset => 'Tanpa preset';

  @override
  String get cardCustomize => 'Atur di kartu';

  @override
  String get hideBroadcastContent => 'Sembunyikan konten di Broadcast';

  @override
  String get presetDefaults => 'Preset awal per jenis konten';

  @override
  String get presetBack => 'Kembali ke preset';

  @override
  String get presetAutoOn => 'Terapkan preset otomatis';

  @override
  String get presetNew => 'Tambah preset';

  @override
  String get presetNewName => 'Nama preset baru';

  @override
  String get presetAddLayer => 'Tambah lapisan';

  @override
  String get addSlideText => 'Teks slide (berganti tiap slide)';

  @override
  String get addFixedText => 'Teks tetap (sama di semua slide)';

  @override
  String get textBackground => 'Latar teks';

  @override
  String get textBackgroundHint => 'Ada di belakang teks utama dan mengikuti lebar serta jumlah barisnya.';

  @override
  String get textBackgroundStyle => 'Gaya';

  @override
  String get textBackgroundBox => 'Kotak';

  @override
  String get textBackgroundFade => 'Pudar';

  @override
  String get textBackgroundLines => 'Per baris';

  @override
  String get textBackgroundGlass => 'Kaca';

  @override
  String get textBackgroundSides => 'Jarak samping';

  @override
  String get textBackgroundEnds => 'Jarak atas-bawah';

  @override
  String get textBackgroundRemove => 'Hapus latar teks';

  @override
  String get textBackgroundRemoveTip => 'Hapus latar teks. Menghapus kotak di belakang teks. Ctrl+Z mengembalikannya.';

  @override
  String get textBackgroundAdd => 'Tambah latar teks';

  @override
  String get textBackgroundAddTip =>
      'Tambah latar teks. Memasang kotak gelap di belakang teks dan membuka pengaturannya. Ctrl+Z menghapusnya.';

  @override
  String get textBackgroundEdit => 'Atur latar teks';

  @override
  String get textBackgroundEditTip =>
      'Atur latar teks. Membuka pengaturan kotak di belakang teks. Tidak ada yang berubah sampai Anda mengubah pengaturan.';

  @override
  String get shapeForm => 'Bentuk';

  @override
  String get shapeRectangle => 'Persegi panjang';

  @override
  String get shapeEllipse => 'Lingkaran';

  @override
  String get shapeTriangle => 'Segitiga';

  @override
  String get shapeRightTriangle => 'Segitiga siku-siku';

  @override
  String get shapeDiamond => 'Belah ketupat';

  @override
  String get shapePolygon => 'Segi banyak';

  @override
  String get shapeStar => 'Bintang';

  @override
  String get shapeArrow => 'Panah';

  @override
  String get shapeDoubleArrow => 'Panah dua arah';

  @override
  String get shapeChevron => 'Chevron';

  @override
  String get shapeCross => 'Tanda tambah';

  @override
  String get shapeHeart => 'Hati';

  @override
  String get shapeBubble => 'Balon percakapan';

  @override
  String get shapeLine => 'Garis';

  @override
  String get shapeSides => 'Jumlah sisi';

  @override
  String get shapePoints => 'Jumlah sudut';

  @override
  String get shapeDepth => 'Kedalaman sudut';

  @override
  String get shapeCorner => 'Sudut membulat';

  @override
  String get shapeThickness => 'Tebal';

  @override
  String get shapeFill => 'Isi';

  @override
  String get shapeFillColour => 'Warna';

  @override
  String get shapeGradient => 'Gradasi';

  @override
  String get shapeNoFill => 'Kosong';

  @override
  String get shapeGradientEnd => 'Warna akhir';

  @override
  String get shapeGradientKind => 'Jenis';

  @override
  String get shapeLinear => 'Lurus';

  @override
  String get shapeRadial => 'Melingkar';

  @override
  String get shapeAngle => 'Arah';

  @override
  String get shapeLineStyle => 'Gaya garis';

  @override
  String get shapeSolid => 'Utuh';

  @override
  String get shapeDashed => 'Putus-putus';

  @override
  String get shapeDotted => 'Titik-titik';

  @override
  String get shapeRotation => 'Putar';

  @override
  String get shapeFlipH => 'Balik mendatar';

  @override
  String get shapeFlipHTip =>
      'Balik mendatar. Membalik bentuk dari kiri ke kanan. Tekan tombol ini lagi untuk mengembalikannya.';

  @override
  String get shapeFlipV => 'Balik tegak';

  @override
  String get shapeFlipVTip =>
      'Balik tegak. Membalik bentuk dari atas ke bawah. Tekan tombol ini lagi untuk mengembalikannya.';

  @override
  String get shapeEffects => 'Efek';

  @override
  String get shapeShadow => 'Bayangan';

  @override
  String get shapeSoften => 'Tepi lembut';

  @override
  String get presetSlideText => 'Teks slide';

  @override
  String get presetFixedText => 'Teks tetap';

  @override
  String get presetTextSource => 'Sumber teks';

  @override
  String get presetVerse => 'Teks ayat';

  @override
  String get presetReference => 'Rujukan ayat';

  @override
  String get presetOpacity => 'Opasitas';

  @override
  String get presetLayers => 'Lapisan';

  @override
  String get presetMoveBack => 'Geser lapisan ke belakang';

  @override
  String get presetMoveFront => 'Geser lapisan ke depan';

  @override
  String get liveLyricsDraft => 'Draf lirik';

  @override
  String get liveLyricsProtected =>
      'Perubahan pada slide yang tayang belum tampil sampai Anda memilih Terapkan ke Live';

  @override
  String get liveLyricsPending => 'Draf ini belum tayang';

  @override
  String get liveDraftPreview => 'Draf, belum tayang';

  @override
  String get liveLyricsOnAir => 'Sudah tayang';

  @override
  String get liveLyricsOffAir => 'Lirik ini sudah tidak tayang';

  @override
  String get liveLyricsApply => 'Terapkan ke Live';

  @override
  String get liveLyricsDefer => 'Simpan tanpa tayang';

  @override
  String get liveLyricsDeferHint =>
      'Lirik di layar tetap sama. Pilih ulang slide atau lanjutkan untuk memakai lirik baru.';

  @override
  String get liveLyricsSave => 'Simpan perubahan';

  @override
  String get quickLyricsInsert => 'Sisipkan slide';

  @override
  String quickLyricsAfter(String slide) {
    return 'Setelah $slide';
  }

  @override
  String get quickLyricsRepeat => 'Perubahan berlaku setiap kali bagian ini diulang';

  @override
  String get quickLyricsAuto => 'Perubahan tersimpan otomatis';

  @override
  String get quickLyricsMissing => 'Slide lirik ini tidak tersedia.';

  @override
  String get quickLyricsReadOnly => 'Anda dapat melihat lirik ini. Hanya operator yang dapat mengeditnya.';

  @override
  String get quickLyricsBlank => 'Isi lirik untuk menyimpan slide ini';

  @override
  String get quickLyricsOffline => 'Booth terputus. Biarkan draf ini terbuka.';

  @override
  String get quickLyricsFailed => 'Lirik belum tersimpan. Draf Anda masih ada.';

  @override
  String get quickLyricsLoading => 'Memuat lirik…';

  @override
  String get liveAddMissing => 'Segmen semula sudah tidak tersedia. Periksa rundown.';

  @override
  String get liveMediaMoved => 'Kartu tujuan pindah atau dihapus. Tutup panel ini dan pilih tujuan lagi.';

  @override
  String get liveAddWaiting => 'Tunggu hingga pengiriman file selesai';

  @override
  String get liveAddSong => 'Tambah lagu';

  @override
  String get liveAddText => 'Tambah teks';

  @override
  String get liveInsertAfter => 'Sisipkan slide setelah ini';

  @override
  String liveAddTo(String name) {
    return 'Tambah ke $name';
  }

  @override
  String get liveEditNext => 'Slide berikutnya saat mengedit';

  @override
  String get liveAddTitle => 'Judul lagu (opsional)';

  @override
  String get deckReview => 'Periksa file';

  @override
  String get deckNewCopy => 'Ganti file';

  @override
  String get deckReference => 'Ganti dari pustaka';

  @override
  String get deckBefore => 'Kartu saat ini';

  @override
  String get deckRangeStart => 'Halaman awal';

  @override
  String get deckRangeEnd => 'Halaman akhir';

  @override
  String deckPageLabel(String n) {
    return 'Halaman $n';
  }

  @override
  String get deckReviewRange => 'Pilih rentang halaman baru sebelum mengganti file';

  @override
  String get deckReviewLive => 'Menyimpan revisi tidak mengubah slide yang sedang tayang.';

  @override
  String get deckReviewSaved => 'Kartu diperbarui';

  @override
  String get deckRisks => 'Halaman yang perlu diperiksa';

  @override
  String get deckComplex =>
      'Bandingkan format teks, objek, dan urutan klik dengan berkas asli. Tayangan memakai gambar diam.';

  @override
  String get deckWrap => 'Periksa font yang hilang dan teks yang keluar dari kotak';

  @override
  String get deckUnverified =>
      'Booth merender file ini. Bandingkan dengan PDF dari pembicara untuk memeriksa tata letak.';

  @override
  String get deckFixText => 'Perbaiki teks';

  @override
  String get deckFixParagraph => 'Paragraf';

  @override
  String deckCorrections(String n) {
    return 'Perubahan teks ($n)';
  }

  @override
  String get deckDiscardCorrections =>
      'Tutup tanpa menyimpan perubahan terakhir? Perubahan yang sudah tersimpan tetap berlaku.';

  @override
  String deckInvalidParagraph(String page) {
    return 'Periksa teks di halaman $page. Isi dengan paragraf singkat dalam satu baris.';
  }

  @override
  String get deckRestoreParagraph => 'Kembalikan paragraf asli';

  @override
  String get deckNoFontChoice => 'Belum ada pengganti yang sesuai. Impor PDF dari pembicara.';

  @override
  String get deckFixNote => 'Font tidak tersedia · Pilih font pengganti.';

  @override
  String deckCorrectPage(String n) {
    return 'Teks halaman $n';
  }

  @override
  String get slideNewPage => 'Versi baru';

  @override
  String slideTakeRevision(int number) {
    return 'Versi lama masih tayang. Pilih slide $number untuk memperbarui.';
  }

  @override
  String get deckTakeRevision => 'Versi lama masih tayang. Pilih halaman atau tekan Spasi untuk memakai salinan.';

  @override
  String get deckChooseRevision => 'File lama masih tayang. Pilih halaman dari file baru untuk melanjutkan.';

  @override
  String get deckSourceAgain => 'Impor ulang PPTX asli untuk memperbaiki teks atau font';

  @override
  String get deckAmbiguous => 'Paragraf ini belum bisa diperbaiki di sini. Gunakan file asli atau PDF.';

  @override
  String deckIssuePage(String n) {
    return 'Periksa halaman $n';
  }

  @override
  String get deckLabelNew => 'Revisi';

  @override
  String get deckResetReview => 'Kembali ke file saat ini';

  @override
  String motionPair(String first, String second) {
    return '$first dan $second';
  }

  @override
  String motionCount(int count) {
    return '$count layar';
  }

  @override
  String get songAuto => 'Otomatis';

  @override
  String get songOutputs => 'Pengaturan output';

  @override
  String songSaveHint(String name) {
    return '$name · Pilih untuk menyimpan latar jemaat di kartu ini';
  }

  @override
  String songDraftHint(String name) {
    return '$name · Pilih untuk melihat di pratinjau layar ini';
  }

  @override
  String songMoodHint(String name) {
    return '$name · myPresenter memilih animasi tiap slide.';
  }

  @override
  String songEffectHint(String name) {
    return '$name · Pilih untuk memakai efek ini di pratinjau';
  }

  @override
  String get songSampleStart => 'Nyanyikan';

  @override
  String get songSampleWord => 'pujian';

  @override
  String get songSampleOld => 'syukur';

  @override
  String get songSearch => 'Cari latar';

  @override
  String get songDraftTip => 'Latar. Membuka semua latar untuk layar ini. Tekan Esc untuk kembali tanpa perubahan.';

  @override
  String songPickTip(String name) {
    return '$name. Menyimpan latar ini di kartu lagu untuk layar jemaat. Pilih Urungkan untuk mengembalikan latar sebelumnya.';
  }

  @override
  String songDraftPickTip(String name) {
    return '$name. Mengubah latar di pratinjau layar ini. Pilih Urungkan untuk mengembalikan latar sebelumnya.';
  }

  @override
  String get songFileTip =>
      'File. Membuka koleksi gambar dan video untuk layar ini. Tekan Esc untuk kembali tanpa perubahan.';

  @override
  String songCardTip(String name) {
    return '$name. Perubahan berikutnya berlaku untuk semua slide di kartu ini. Anda bisa memilih satu slide saja.';
  }

  @override
  String songSlideTip(String name) {
    return '$name. Perubahan berikutnya berlaku setiap kali slide ini muncul. Pilih kartu untuk mengubah semua slide.';
  }

  @override
  String get songAnimationTip =>
      'Animasi lirik. Membuka pilihan efek teks untuk layar yang dipilih. Tutup bagian ini untuk menyembunyikan pilihan.';

  @override
  String get songByMood => 'Ikuti suasana';

  @override
  String get songByAnimation => 'Animasi tetap';

  @override
  String get songAccentTip =>
      'Sorot kata. Mengatur efek pada kata tertentu di layar ini. Pilih Mati untuk menghapus efek.';

  @override
  String get songFlowTip =>
      'Saat lirik berganti. Mengatur perpindahan ke slide berikutnya di layar ini. Pilih Mati untuk menghapus efek.';

  @override
  String get songEntryTip =>
      'Cara lirik muncul. Menampilkan pilihan suasana dan animasi tetap untuk layar ini. Pilih Urungkan untuk mengembalikan pilihan sebelumnya.';

  @override
  String songFilePriority(String name) {
    return 'File “$name” menutupi latar lain pada slide ini.';
  }

  @override
  String get songRemoveCardFile => 'Lepas file latar kartu';

  @override
  String get songSlidePriority => 'Slide ini punya latar sendiri. Ubah di tata letak slide.';

  @override
  String songFixed(String name) {
    return 'Slide ini memakai latar kartu “$name”. Pilih kartu untuk mengubahnya.';
  }

  @override
  String get songScope => 'Latar dan animasi untuk';

  @override
  String get songScopeBackground => 'Latar untuk';

  @override
  String get songScopeMotion => 'Animasi untuk';

  @override
  String get songAnimation => 'Animasi lirik';

  @override
  String songAlpha(String screen) {
    return '$screen menampilkan lirik tanpa latar. Anda bisa mengubahnya di Output pada komputer booth.';
  }

  @override
  String get songAlphaTip =>
      'Pengaturan output. Membuka pengaturan layar jemaat. Tutup tanpa memilih Terapkan untuk membatalkan.';

  @override
  String get songFile => 'File…';

  @override
  String get songUpdateCore => 'Perbarui myPresenter di komputer booth untuk memakai latar bergerak dan suasana lagu.';

  @override
  String get songPhrase => 'Pilih kata awal dan akhir';

  @override
  String get songAccent => 'Sorot kata';

  @override
  String get songFlow => 'Saat lirik berganti';

  @override
  String get songReset => 'Atur ulang efek kata dan transisi';

  @override
  String get songResetTip =>
      'Atur ulang efek kata dan transisi. Mengembalikan efek kata dan transisi bawaan layar ini. Pilih Urungkan untuk mengembalikan perubahan Anda.';

  @override
  String get songWordTip =>
      'Pilih kata. Menekankan kata pada slide ini di layar pilihan Anda. Pilih lagi untuk menghapusnya.';

  @override
  String songGuide(String scope) {
    return 'Untuk memilih kata, pilih satu slide di “$scope”.';
  }

  @override
  String get songNoScene => 'Latar yang sudah dipilih tetap dipakai.';

  @override
  String get songProtected => 'Latar layar ini tetap transparan.';

  @override
  String get songRestore => 'Ikuti suasana lagu';

  @override
  String get songProfile => 'Latar dan animasi lirik';

  @override
  String get songDisable => 'Matikan gerak otomatis';

  @override
  String get songProfile1 => 'Penyembahan intim';

  @override
  String get songProfile2 => 'Doa dan penyerahan';

  @override
  String get songProfile3 => 'Penyembahan megah';

  @override
  String get songProfile4 => 'Himne khidmat';

  @override
  String get songProfile5 => 'Pujian penuh sukacita';

  @override
  String get songProfile6 => 'Perayaan gospel';

  @override
  String get songProfile7 => 'Kemenangan';

  @override
  String get songProfile8 => 'Akustik';

  @override
  String get songProfile9 => 'Penyembahan hening';

  @override
  String get songProfile10 => 'Menuju klimaks';

  @override
  String get songAccent1 => 'Berpendar';

  @override
  String get songAccent2 => 'Pertajam kata';

  @override
  String get songAccent3 => 'Perbesar sesaat';

  @override
  String get songAccent4 => 'Sapuan cahaya';

  @override
  String get songAccent5 => 'Munculkan lebih awal';

  @override
  String get songAccent6 => 'Angkat sedikit';

  @override
  String get songFlow1 => 'Pertahankan kata yang sama';

  @override
  String get songFlow2 => 'Ganti baris yang berubah';

  @override
  String get songFlow3 => 'Pudar bersamaan';

  @override
  String get songFlow4 => 'Perbesar lirik';

  @override
  String get songFlow5 => 'Tahan kata sebelumnya';

  @override
  String get songFlow6 => 'Geser ke atas';

  @override
  String get songChangeEntry => 'Cara lirik muncul';

  @override
  String get songMotionSuggestion => 'Saran gerak';

  @override
  String get songAutoEffect => 'Efek masuk otomatis';

  @override
  String get motionLightSweep => 'Sapuan cahaya';

  @override
  String get motionRadiant => 'Worship · Bercahaya';

  @override
  String get motionUnveilLines => 'Buka dari tengah';

  @override
  String get motionHopeful => 'Worship · Penuh harapan';

  @override
  String get motionCurtainLines => 'Terbit dari balik garis';

  @override
  String get motionDawn => 'Worship · Fajar';

  @override
  String get motionGatherLines => 'Rapatkan spasi huruf';

  @override
  String get motionSpacious => 'Worship · Lapang';

  @override
  String get motionCascadeLetters => 'Huruf berjatuhan';

  @override
  String get motionRain => 'Worship · Hujan';

  @override
  String get motionSwingWords => 'Ayunan kata';

  @override
  String get motionPlayful => 'Gospel · Riang';

  @override
  String get motionBounceWords => 'Pantulan kata';

  @override
  String get motionGroove => 'Gospel · Berirama';

  @override
  String get motionFoldWords => 'Buka lipatan kata';

  @override
  String get motionConfident => 'Gospel · Mantap';

  @override
  String get motionScatterLetters => 'Huruf menyebar';

  @override
  String get motionSparkle => 'Gospel · Berkilau';

  @override
  String get motionElasticLines => 'Regangkan baris';

  @override
  String get motionCarousel => 'Gulir vertikal';

  @override
  String get motionAround => 'Opasitas lirik atas dan bawah';

  @override
  String get motionAroundResetTip =>
      'Atur ulang opasitas. Mengembalikan opasitas lirik atas dan bawah ke nilai bawaan. Ctrl+Z mengembalikan nilai Anda.';

  @override
  String get motionCarouselHint =>
      'Gulir vertikal · Naik saat slide berganti. Lirik sebelum dan sesudahnya ikut terlihat.';

  @override
  String get motionCarouselAloneHint =>
      'Gulir vertikal · Naik saat slide berganti. Di Broadcast, lirik muncul satu per satu.';

  @override
  String get motionTriumphant => 'Gospel · Kemenangan';

  @override
  String get motionEffect => 'Efek masuk';

  @override
  String get motionFocusLetters => 'Fokus per huruf';

  @override
  String get motionFocusWords => 'Fokus per kata';

  @override
  String get motionPopWords => 'Lenting per kata';

  @override
  String get motionWaveLetters => 'Gelombang huruf';

  @override
  String get motionSlideLines => 'Geser dari sisi bergantian';

  @override
  String get motionZoomLines => 'Perbesar per baris';

  @override
  String get motionReflective => 'Worship · Reflektif';

  @override
  String get motionPeaceful => 'Worship · Teduh';

  @override
  String get motionReverent => 'Worship · Khidmat';

  @override
  String get motionGentle => 'Worship · Lembut';

  @override
  String get motionMajestic => 'Worship · Megah';

  @override
  String get motionPrayer => 'Worship · Doa';

  @override
  String get motionJoyful => 'Gospel · Sukacita';

  @override
  String get motionCelebration => 'Gospel · Perayaan';

  @override
  String get motionDynamic => 'Gospel · Dinamis';

  @override
  String get motionBold => 'Gospel · Tegas';

  @override
  String get motionBright => 'Gospel · Ceria';

  @override
  String get motionSongPreset => 'Preset Lagu';

  @override
  String get motionThisCard => 'Kartu lagu ini';

  @override
  String motionSlide(int number) {
    return 'Slide $number';
  }

  @override
  String get motionFollowSlide => 'Ikuti animasi bersama slide ini';

  @override
  String get motionFollowCard => 'Ikuti kartu lagu';

  @override
  String get motionFollowPreset => 'Ikuti preset Lagu';

  @override
  String get motionSharedScreens => 'Layar tanpa efek sendiri';

  @override
  String get motionStageOnly => 'Jika animasi aktif, hanya lirik saat ini yang bergerak.';

  @override
  String motionActive(String screen, String source) {
    return 'Tayangan berikut di $screen · $source';
  }

  @override
  String motionTargets(String screens) {
    return 'Berlaku untuk $screens';
  }

  @override
  String get motionExcluded => 'Semua layar punya pengaturan sendiri untuk slide ini.';

  @override
  String get motionRepeat => 'Berlaku juga saat slide ini diulang.';

  @override
  String get motionImmediate => 'Tampilkan langsung';

  @override
  String get motionScope => 'Terapkan animasi ke';

  @override
  String get motionShared => 'Animasi bawaan';

  @override
  String motionOwn(String name) {
    return 'Hanya $name';
  }

  @override
  String get motionAdaptive => 'Persingkat untuk lirik padat';

  @override
  String get motionStyle => 'Coba gaya';

  @override
  String get motionSharedPreview => 'Bawaan';

  @override
  String get motionHere => 'Layar ini';

  @override
  String get confidenceNext => 'Judul kartu berikutnya';

  @override
  String get confidenceHost => 'Pembawa acara';

  @override
  String get confidenceSpeaker => 'Pembicara';

  @override
  String get confidenceLeader => 'Pemimpin pujian';

  @override
  String get recoveryOffer => 'Pulihkan sesi';

  @override
  String recoveryTime(String time) {
    return 'Terakhir tayang pukul $time';
  }

  @override
  String get recoveryInspect => 'Periksa slide terakhir sebelum melanjutkan. Audio dan video tetap berhenti di sini.';

  @override
  String get recoveryChanged => 'Isi atau urutan berubah. Pilih slide yang benar di Live.';

  @override
  String get recoveryMissing => 'Sumber tidak tersedia. Periksa kartu ini di Kesiapan.';

  @override
  String get recoveryCheckOutputs => 'Periksa layar yang disembunyikan sebelum melanjutkan';

  @override
  String get recoveryPrep => 'Siapkan slide ini';

  @override
  String get recoveryReady => 'Slide siap. Tekan Spasi untuk menayangkannya.';

  @override
  String get recoveryDismiss => 'Abaikan';

  @override
  String recoveryAgain(String n) {
    return 'Pengulangan $n';
  }

  @override
  String get graphicTitle => 'Nama pembicara atau pokok khotbah';

  @override
  String get graphicPerson => 'Nama pembicara';

  @override
  String get graphicSermon => 'Pokok khotbah';

  @override
  String get graphicRole => 'Peran atau judul (opsional)';

  @override
  String get graphicNote => 'Penjelasan (opsional)';

  @override
  String graphicOn(String name) {
    return 'Tayangkan di $name';
  }

  @override
  String get graphicTime => 'Tampilkan selama';

  @override
  String get graphicDurationCustom => 'Durasi lain…';

  @override
  String get graphicDurationBounds => 'Durasi (1–600 detik)';

  @override
  String get graphicTimeInvalid => 'Masukkan durasi 1 sampai 600 detik.';

  @override
  String get graphicDurationUndo => 'Kembali ke pilihan durasi';

  @override
  String get graphicHold => 'Sampai disembunyikan';

  @override
  String get graphicKeep => 'Simpan draf';

  @override
  String get graphicStyle => 'Teks yang ditayangkan';

  @override
  String get graphicTooLong => 'Persingkat teks agar mudah dibaca';

  @override
  String graphicSeconds(String n) {
    return '$n detik';
  }

  @override
  String get graphicOutput => 'Layar tujuan';

  @override
  String monitorOpenWindow(String name) {
    return 'Buka $name di jendela';
  }

  @override
  String get monitorPinned => 'Selalu di depan';

  @override
  String get monitorFull => 'Layar penuh';

  @override
  String get monitorReturn => 'Keluar dari layar penuh';

  @override
  String monitorClosed(String time) {
    return 'Terputus · gambar terakhir $time';
  }

  @override
  String get monitorNoFrame => 'Menunggu gambar pertama';

  @override
  String get monitorBlocked => 'Izinkan jendela pop-up untuk membuka monitor';

  @override
  String get graphicHeadline => 'Judul';

  @override
  String get graphicWrap => 'Bagi jadi dua baris';

  @override
  String get graphicDark => 'Gelap';

  @override
  String get graphicLight => 'Terang';

  @override
  String get graphicBehind => 'Latar pratinjau';

  @override
  String get graphicBehindTip =>
      'Latar pratinjau. Mengubah latar di pratinjau operator saja. Pilih latar sebelumnya untuk mengembalikannya.';

  @override
  String get graphicPrepare => 'Siapkan pokok khotbah';

  @override
  String get graphicChanged => 'Grafis sudah berganti. Periksa layar yang sedang tayang.';

  @override
  String get graphicMissing => 'Pilih layar yang tersedia';

  @override
  String get graphicSaved => 'Draf grafis siap di Alat Live';

  @override
  String recoveryMatch(String n) {
    return 'Kemungkinan cocok · halaman $n. Periksa isi terbaru di Edit.';
  }

  @override
  String get recoveryActive => 'Booth sudah berpindah. Periksa posisi Live.';

  @override
  String get recoveryRetry => 'Booth belum mengonfirmasi posisi. Coba lagi.';

  @override
  String get standby => 'Logo atau layar hitam';

  @override
  String get standbyShowLogo => 'Tampilkan logo';

  @override
  String get standbyShowBlack => 'Tampilkan layar hitam';

  @override
  String get standbyKeywords => 'logo hitam kosong jeda standby';

  @override
  String get standbyLogo => 'Logo';

  @override
  String get standbyBlack => 'Layar hitam';

  @override
  String get standbyUseBlack => 'Pakai hitam';

  @override
  String get standbyPicture => 'Logo di layar';

  @override
  String standbyTipOn(String label, String key) {
    return '$label aktif. Tekan $key untuk menampilkan kembali slide yang sama. Slide lain yang Anda pilih juga mengakhirinya.';
  }

  @override
  String standbyTipLogo(String key) {
    return 'Logo ($key). Menampilkan logo di semua layar kecuali Stage, yang tetap menampilkan lirik dan timer. Tekan $key lagi untuk menampilkan slide yang sama.';
  }

  @override
  String standbyTipBlack(String key) {
    return 'Layar hitam ($key). Semua layar kecuali Stage menjadi hitam, dan Stage tetap menampilkan lirik dan timer. Tekan $key lagi untuk menampilkan slide yang sama.';
  }

  @override
  String get laptopCard => 'Laptop pembicara';

  @override
  String get laptopOpen => 'Di laptop, buka';

  @override
  String get laptopCode => 'Kode';

  @override
  String get laptopWaiting => 'Menunggu laptop';

  @override
  String get laptopConnecting => 'Menyambungkan…';

  @override
  String get laptopConnected => 'Laptop tersambung';

  @override
  String laptopFps(int fps) {
    return '$fps fps';
  }

  @override
  String get laptopSound => 'dengan suara';

  @override
  String get laptopNoSound => 'tanpa suara';

  @override
  String get laptopNoCode => 'Kode belum tersedia. Periksa Akses booth dan koneksi internet.';

  @override
  String get laptopStageOn => 'Tampilkan kode di Stage';

  @override
  String get laptopStageOff => 'Hapus kode dari Stage';

  @override
  String laptopStageText(String page, String code) {
    return 'Laptop: $page · kode $code';
  }

  @override
  String get laptopDisconnect => 'Putuskan sambungan laptop';

  @override
  String get laptopDisconnectTip => 'Pembicara dapat menyambung lagi dengan kode yang sama';

  @override
  String get laptopDisconnectTitle => 'Putuskan sambungan laptop?';

  @override
  String get laptopDisconnectLive =>
      'Laptop sedang tayang. Layar tetap menampilkan gambar terakhirnya sampai Anda menayangkan kartu lain.';

  @override
  String get readyLaptopNoCode => 'Laptop pembicara belum bisa tersambung. Periksa Akses booth.';

  @override
  String get laptopNoCodeShort => 'Kode belum tersedia';

  @override
  String get laptopNoAccess => 'Kode belum tersedia. Di Akses booth, nyalakan Izinkan akses jarak jauh.';

  @override
  String get laptopNoGateway => 'Kode belum tersedia: komputer booth belum tersambung ke internet. Periksa koneksinya.';

  @override
  String get laptopGettingCode => 'Mengambil kode…';

  @override
  String get cancelTip => 'Batal. Menutup tanpa menyimpan. Tidak ada yang berubah.';

  @override
  String get closeTip => 'Tutup. Menutup panel ini. Tidak ada yang hilang.';

  @override
  String get tryAgainTip => 'Coba lagi. Mengulang langkah yang gagal. Hal lain tidak berubah.';

  @override
  String get clearSearchTip => 'Hapus pencarian. Mengosongkan kotak pencarian. Tidak ada yang dihapus.';

  @override
  String get undoTip => 'Urungkan. Membatalkan perubahan terakhir Anda.';

  @override
  String get redoTip => 'Ulangi perubahan. Menjalankan lagi perubahan yang Anda urungkan.';

  @override
  String get emergencyTip => 'Darurat. Membuka Bantuan di langkah darurat. Layar tidak berubah.';

  @override
  String get clearBackgroundTip =>
      'Kosongkan latar. Mengosongkan gambar atau video latar dari layar. Tekan F3 lagi untuk mengembalikannya.';

  @override
  String get liveBackgroundOff => 'Latar mati';

  @override
  String get liveBackgroundOffTip => 'Latar mati. Menampilkan latar di layar lagi. Tekan F3 untuk mematikannya lagi.';

  @override
  String get clearPropsTip => 'Kosongkan grafis. Menghapus grafis dari layar. Ctrl+Z mengembalikannya.';

  @override
  String get clearAudioTip =>
      'Kosongkan audio. Menghentikan audio yang sedang diputar. Ctrl+Z memutar lagi trek itu dari awal.';

  @override
  String get clearMsgTip => 'Kosongkan pesan Stage. Mengosongkan pesan dari layar Stage. Ctrl+Z mengembalikannya.';

  @override
  String get clearSlideTip =>
      'Kosongkan slide. Menghilangkan slide dari layar. Latar dan musik tetap ada. Tombol Tampilkan kembali menayangkan slide itu lagi.';

  @override
  String monitorOpenWindowTip(String name) {
    return 'Buka $name di jendela. Menampilkan tampilan langsung $name di jendelanya sendiri. Layar tidak berubah.';
  }

  @override
  String get openDetailsTip => 'Lihat detail. Membuka detail layar ini. Layar tidak berubah.';

  @override
  String get liveStageTimerTip =>
      'Timer Stage. Membuka panel timer Stage. Tidak ada yang mulai sampai Anda memulai timer.';

  @override
  String liveScreenShowTip(String screen) {
    return 'Tampilkan kembali tayangan di $screen. Menayangkan lagi tayangan di $screen. Sembunyikan tayangan di $screen menyembunyikannya lagi.';
  }

  @override
  String liveScreenHideTip(String screen) {
    return 'Sembunyikan tayangan di $screen. Menyembunyikan tayangan di $screen. Tampilkan kembali tayangan di $screen memunculkannya lagi.';
  }

  @override
  String get settingsTip => 'Pengaturan. Membuka pengaturan. Layar tidak berubah.';

  @override
  String get deckStopTip => 'Matikan remote slide. Remote tidak lagi menggerakkan slide. Slide yang tayang tetap.';

  @override
  String get deckEnableTip =>
      'Aktifkan remote slide. Setelah itu Page Up dan Page Down pada remote Anda menggerakkan slide. Berlaku sampai Anda berpindah kartu.';

  @override
  String get phoneShowTip =>
      'Tampilkan QR dan tautan. Menampilkan kode untuk menghubungkan HP atau tablet sebagai remote. Layar tidak berubah.';

  @override
  String get phoneLocalOnlyTip =>
      'Gunakan jaringan lokal. Membuat kode baru yang hanya berlaku di jaringan ini. Layar tidak berubah.';

  @override
  String get phoneStopTip => 'Putuskan HP. HP tidak lagi dapat menggerakkan slide. Anda dapat menghubungkannya lagi.';

  @override
  String get phoneHideTip => 'Tutup kode QR. Menyembunyikan kode di panel ini. Tautan tetap berlaku.';

  @override
  String get phoneCancelTip => 'Batal. Menutup kode dan menghentikan penyambungan. Tautan tidak berlaku lagi.';

  @override
  String get phonePairTip =>
      'Hubungkan HP atau tablet. Menampilkan kode untuk menghubungkan HP atau tablet sebagai remote. Layar tidak berubah.';

  @override
  String get phoneHideDialogTip => 'Tutup kode QR. Menutup jendela ini. Layar tidak berubah.';

  @override
  String get phoneCopyTip => 'Salin tautan. Menaruh tautan di papan klip. Hal lain tidak berubah.';

  @override
  String get phoneCopiedTip =>
      'Tautan disalin. Tautan sudah ada di papan klip. Pilih lagi untuk menyalinnya sekali lagi.';

  @override
  String get graphicCloseTip => 'Tutup. Menutup editor grafis tanpa menyimpan. Layar tidak berubah.';

  @override
  String get graphicWrapTip =>
      'Bagi jadi dua baris. Memindahkan kata setelah spasi tengah ke kolom kedua. Tidak ada yang disimpan sampai Anda memilih Simpan draf.';

  @override
  String get graphicDurationUndoTip =>
      'Kembali ke pilihan durasi. Menutup kolom durasi sendiri dan menampilkan pilihan durasi lagi. Angka yang Anda ketik tidak dipakai.';

  @override
  String get graphicKeepTip => 'Simpan draf. Menyimpan grafis ini di Alat Live. Layar tidak berubah.';

  @override
  String graphicOnTip(String name) {
    return 'Tayangkan di $name. Menampilkan grafis ini di $name sekarang. Pilih Sembunyikan grafis ini untuk mengakhirinya.';
  }

  @override
  String get graphicPrepareTip => 'Siapkan pokok khotbah. Membuka editor grafis. Layar tidak berubah.';

  @override
  String get laptopStageOnTip =>
      'Tampilkan kode di Stage. Mengganti pesan Stage dengan halaman dan kode laptop. Layar lain tidak berubah.';

  @override
  String get laptopStageOffTip =>
      'Hapus kode dari Stage. Menghilangkan kode dari layar Stage. Layar lain tidak berubah.';

  @override
  String get laptopDisconnectBtnTip =>
      'Putuskan sambungan laptop. Mengakhiri sambungan dengan laptop pembicara. Pembicara dapat menyambung lagi dengan kode yang sama.';

  @override
  String get boothAccessTip =>
      'Akses booth. Membuka pengaturan akses booth, tempat kode laptop berasal. Layar tidak berubah.';

  @override
  String get liveMediaAddEndTip =>
      'Tambah di akhir. Menambahkan file sebagai kartu di akhir rundown. Layar tidak berubah.';

  @override
  String liveMediaAddAfterTip(String name) {
    return 'Tambah setelah $name. Menambahkan file sebagai kartu setelah $name di rundown. Layar tidak berubah.';
  }

  @override
  String get liveMediaChooseTip =>
      'Pilih file… Membuka jendela untuk memilih gambar atau video. Tidak ada yang ditambahkan sampai Anda menambahkannya.';

  @override
  String get liveMediaPasteTip =>
      'Tempel lokasi file. Mengambil lokasi file dari papan klip dan menyiapkan file itu. Tidak ada yang ditambahkan sampai Anda menambahkannya.';

  @override
  String get clipRetryTip => 'Muat ulang. Memuat pratinjau sekali lagi. Layar tidak berubah.';

  @override
  String get copyContentTip => 'Salin teks. Menaruh teks di papan klip. Hal lain tidak berubah.';

  @override
  String get previewCardTip => 'Pratinjau. Menampilkan kartu ini di daftar slide. Layar tidak berubah.';

  @override
  String get liveBackgroundTip =>
      'Latar. Membuka semua latar di samping slide kartu ini. Tekan lagi untuk menutup. Layar tidak berubah.';

  @override
  String get liveApplySavedTip =>
      'Terapkan ke Live. Menayangkan ulang slide ini dengan perubahan yang sudah disimpan. Untuk kembali, pilih lagi latar atau tampilan yang lama.';

  @override
  String get versesTitle => 'Ayat';

  @override
  String get versesTip =>
      'Ayat. Membuka ayat Alkitab di samping slide presentasi ini. Tekan lagi untuk menutup. Layar tidak berubah.';

  @override
  String get verseFind => 'Cari ayat';

  @override
  String get verseFindHint => 'Cari ayat, misalnya yoh 3 16';

  @override
  String get versesInFile => 'Tertulis di file ini';

  @override
  String get versesInRundown => 'Sudah ada di segmen ini';

  @override
  String get versesEmpty => 'File ini tidak menyebut ayat. Ketik ayat atau beberapa katanya di atas.';

  @override
  String get versePrepare => 'Siapkan ayat ini';

  @override
  String get versePrepareTip => 'Siapkan ayat ini. Ayat ini tayang saat Anda menekan Spasi. Layar belum berubah.';

  @override
  String get verseRowTip =>
      'Klik untuk menayangkan ayat ini. Klik kanan untuk menyiapkannya. Setelah ayat ini, Spasi kembali ke slide presentasi.';

  @override
  String get returnHere => 'Kembali ke sini';

  @override
  String get liveCardAppearanceTip => 'Tampilan kartu. Membuka pengaturan tampilan kartu ini. Layar tidak berubah.';

  @override
  String get inspectorItemTip => 'Detail kartu. Membuka detail kartu ini. Layar tidak berubah.';

  @override
  String get orderForServiceTip =>
      'Urutan lagu. Menampilkan urutan bait, reff, dan pengulangan di kartu ini. Layar tidak berubah.';

  @override
  String get cueForNextTip =>
      'Siapkan slide ini. Slide ini akan tayang saat Anda menekan Spasi. Pilih Batalkan persiapan untuk kembali ke urutan semula.';

  @override
  String get cancelCueTip =>
      'Batalkan persiapan. Menghapus persiapan, sehingga Lanjut kembali mengikuti urutan rundown. Layar tidak berubah.';

  @override
  String get editLyricsAtSlideTip => 'Ubah lirik. Membuka editor lagu di slide ini. Layar tidak berubah.';

  @override
  String get insertSlideAfterTip =>
      'Sisipkan slide setelah ini. Membuka editor lagu untuk menulis slide baru setelah slide ini. Layar tidak berubah.';

  @override
  String get liveAddSongTip =>
      'Tambah lagu. Membuka daftar untuk memilih lagu bagi segmen ini. Tidak ada yang ditambahkan sampai Anda memilih.';

  @override
  String get liveAddTextTip =>
      'Tambah teks. Membuka panel untuk menambah kartu teks ke segmen ini. Tidak ada yang ditambahkan sampai Anda mengonfirmasinya.';

  @override
  String get libraryAddContentTip =>
      'Tambah isi. Membuka panel untuk memilih isi dari pustaka bagi segmen ini. Tidak ada yang ditambahkan sampai Anda memilih.';

  @override
  String get collapseSegmentTip => 'Tutup daftar kartu. Melipat kartu segmen ini di daftar. Tidak ada yang dihapus.';

  @override
  String get expandSegmentTip => 'Buka daftar kartu. Membuka kartu segmen ini di daftar. Layar tidak berubah.';

  @override
  String get runOmitTip =>
      'Lewati segmen ini. Semua kartu segmen ini dilewati pada ibadah ini. Anda dapat memulihkannya.';

  @override
  String get runOmitCardTip => 'Lewati kartu ini. Kartu ini dilewati pada ibadah ini. Anda dapat memulihkannya.';

  @override
  String get runOmitVideoTip => 'Lewati video ini. Video ini dilewati pada ibadah ini. Anda dapat memulihkannya.';

  @override
  String get runRestoreTip =>
      'Pulihkan segmen. Kartu yang dilewati dapat diputar lagi pada ibadah ini. Rundown tidak berubah.';

  @override
  String get runRestoreCardTip =>
      'Pulihkan kartu. Kartu ini dapat diputar lagi pada ibadah ini. Rundown tidak berubah.';

  @override
  String get backToLiveTip =>
      'Kembali ke Live. Keluar dari latihan dan kembali ke Live. Layar sebenarnya tetap seperti semula.';

  @override
  String get practiceAgainTip =>
      'Ulangi latihan ini. Memulai latihan ini lagi dari awal. Layar sebenarnya tidak berubah.';

  @override
  String get practiceNextTip => 'Latihan berikutnya. Membuka latihan berikutnya. Layar sebenarnya tidak berubah.';

  @override
  String get practiceCloseTip =>
      'Tutup latihan. Keluar dari latihan dan kembali ke Live. Layar sebenarnya tidak berubah.';

  @override
  String get frReturnSetupTip =>
      'Kembali ke pengaturan. Keluar dari latihan dan kembali ke langkah pengaturan. Layar sebenarnya tidak berubah.';

  @override
  String get practiceSearchTip => 'Cari. Membuka pencarian lagu dan bacaan. Layar sebenarnya tidak berubah.';

  @override
  String get practiceApplyTip =>
      'Terapkan. Menandai langkah ini selesai. Ini latihan, jadi tata letak sebenarnya tidak berubah.';

  @override
  String get recoveryOfferTip =>
      'Pulihkan sesi. Membuka tinjauan posisi terakhir sesi sebelumnya. Layar tidak berubah.';

  @override
  String get recoveryDismissTip => 'Abaikan. Menyembunyikan tawaran memulihkan sesi terakhir. Layar tidak berubah.';

  @override
  String recoveryHideTip(String name) {
    return '$name. Menyembunyikan isi di layar ini, seperti pada sesi terakhir. Anda dapat menampilkannya lagi.';
  }

  @override
  String get recoveryCloseTip => 'Tutup. Menutup tinjauan ini. Tawaran memulihkan sesi tetap ada.';

  @override
  String get recoveryEditTip => 'Edit rundown. Membuka rundown di Edit pada kartu terakhir. Layar tidak berubah.';

  @override
  String get recoveryPrepTip =>
      'Siapkan slide ini. Menjadikan slide terakhir sebagai yang berikutnya. Tayangan tetap sama sampai Anda menekan Spasi.';

  @override
  String get scriptureFormatTip => 'Format ayat. Membuka pilihan nomor ayat dan nama terjemahan. Layar tidak berubah.';

  @override
  String get backToEditSearchTip => 'Kembali ke rundown. Menutup pencarian. Rundown tidak berubah.';

  @override
  String get bibleSearchTip =>
      'Cari Alkitab. Hasil hanya menampilkan ayat dan bagian Alkitab. Pilih lagi untuk menampilkan semuanya.';

  @override
  String paletteGoTip(String name) {
    return '$name. Membukanya di Edit. Layar tidak berubah.';
  }

  @override
  String get biblesReloadTip => 'Muat ulang Alkitab. Memuat lagi daftar Alkitab. Hal lain tidak berubah.';

  @override
  String get bibleSeeResultsTip =>
      'Kembali ke hasil. Menutup pratinjau dan menampilkan hasil lagi. Tidak ada yang ditambahkan.';

  @override
  String get biblePreviewTip =>
      'Lihat slide. Menampilkan slide yang dibuat dari ayat ini. Tidak ada yang ditambahkan dan layar tidak berubah.';

  @override
  String get bibleResultsTip => 'Hasil. Kembali ke hasil pencarian. Tidak ada yang ditambahkan.';

  @override
  String get bibleSplitAutoTip =>
      'Pas di layar. Aplikasi menentukan berapa slide yang dibutuhkan ayat ini. Pratinjau diperbarui.';

  @override
  String bibleSplitPartsTip(int parts) {
    return '$parts. Membagi ayat menjadi $parts slide. Pratinjau diperbarui.';
  }

  @override
  String get addScriptureTip =>
      'Tambah dan siapkan. Menambahkan ayat ke rundown yang terbuka dan menyiapkannya sebagai berikutnya. Tayangan tetap sama sampai Anda menekan Spasi.';

  @override
  String editAddToSegmentTip(String segment) {
    return 'Tambah ke $segment. Menambahkan ayat ke $segment di rundown. Layar tidak berubah.';
  }

  @override
  String get paletteViewCardTip => 'Lihat kartu. Menampilkan slide kartu ini. Tujuan Spasi tidak berubah.';

  @override
  String openCardInEditTip(String title) {
    return 'Buka di Edit · $title. Membuka kartu ini di Edit. Layar tidak berubah.';
  }

  @override
  String get searchIconTip => 'Cari. Mencari materi, menu, dan perintah. Layar tidak berubah.';

  @override
  String get searchAllTip => 'Cari semua. Mencari materi, menu, dan perintah di mana saja. Layar tidak berubah.';

  @override
  String get backToEditSongTip => 'Kembali ke rundown. Menutup editor lagu. Perubahan Anda tersimpan.';

  @override
  String get endLiveBtnTip =>
      'Akhiri Live. Mengosongkan layar serta menghentikan audio dan timer Stage. Anda ditanya dahulu, dan progres rundown tetap tersimpan.';

  @override
  String get startOverBtnTip =>
      'Mulai lagi. Timer dan progres diatur ulang, kartu yang dilewati dipulihkan, dan pesan Stage dikosongkan. Slide yang tayang tetap.';

  @override
  String rundownOpenTip(String name) {
    return '$name. Membuka rundown ini di Live. Tayangan tidak berubah.';
  }

  @override
  String get runReturnTip => 'Kembali ke waktu ibadah. Kembali ke ringkasan waktu ibadah. Tidak ada yang berubah.';

  @override
  String get runPrepareTip =>
      'Siapkan untuk Spasi. Menyiapkan kartu ini dan menutup panel waktu. Tayangan tetap sama sampai Anda menekan Spasi.';

  @override
  String runTakeTip(String name) {
    return 'Tayangkan $name sekarang. Langsung menggantikan tayangan saat ini dengan $name. Pilih kartu sebelumnya untuk kembali.';
  }

  @override
  String get runApplyTip =>
      'Atur sisa waktu. Mengatur sisa waktu kartu ini sesuai menit yang Anda ketik. Hanya perkiraan yang berubah. Pemutaran dan timer tetap sama.';

  @override
  String get runScheduleTip =>
      'Atur durasi kartu. Membuka rundown agar Anda dapat mengatur durasi tiap kartu. Layar tidak berubah.';

  @override
  String get runExtendTip =>
      'Tambah 15 menit. Menambah 15 menit pada perkiraan waktu kartu ini. Pemutaran dan timer tetap sama.';

  @override
  String get runUpdateTip =>
      'Ubah perkiraan. Membuka kolom untuk mengetik sisa menit kartu ini. Tidak ada yang berubah sampai Anda memilih Atur sisa waktu.';

  @override
  String get runClearTip =>
      'Hapus perkiraan. Menghapus perkiraan Anda untuk kartu ini. Pemutaran dan timer tetap sama.';

  @override
  String get runResetTip =>
      'Pakai durasi rencana. Kembali ke durasi dari rundown untuk kartu ini. Pemutaran dan timer tetap sama.';

  @override
  String get runGoCardTip =>
      'Lewati video yang tayang… Membuka pemeriksaan kartu berikutnya. Layar tidak berubah sampai Anda menayangkan kartu itu.';

  @override
  String get runGoNextTip =>
      'Akhiri segmen ini… Membuka pemeriksaan kartu pertama setelah segmen ini. Layar tidak berubah sampai Anda menayangkan kartu itu.';

  @override
  String get copySlideTextTip =>
      'Salin teks slide. Menaruh teks slide atau slide yang dipilih di papan klip. Slide tidak berubah.';

  @override
  String get deselectSlideTip =>
      'Batalkan pilihan slide. Mengeluarkan slide ini dari pilihan Anda. Slide tidak berubah.';

  @override
  String get selectSlideTip => 'Pilih slide. Menambahkan slide ini ke pilihan Anda. Slide tidak berubah.';

  @override
  String get selectAllSlidesTip => 'Pilih semua slide. Memilih setiap slide di daftar ini. Slide tidak berubah.';

  @override
  String get cardSelectNoneTip => 'Batal pilih semua. Mengosongkan pilihan Anda. Slide tidak berubah.';

  @override
  String get rdOpenCardTip => 'Buka kartu. Membuka kartu yang masih perlu isi di Edit. Layar tidak berubah.';

  @override
  String get rdOpenCardViewTip => 'Buka kartu. Menampilkan kartu ini di daftar slide. Layar tidak berubah.';

  @override
  String get rdOpenLiveTip => 'Buka di Live. Membuka rundown ini di Live. Tayangan tidak berubah.';

  @override
  String get rdInEditTip => 'Edit rundown. Membuka rundown ini di Edit untuk menambah kartu. Layar tidak berubah.';

  @override
  String get tileSizeTip => 'Ukuran pratinjau slide. Pilih ukuran slide di panel tengah. Tayangan tetap sama.';

  @override
  String get tileFitTip =>
      'Pas di layar. Semua slide tampil di panel tengah dengan huruf sebesar mungkin. Tayangan tetap sama.';

  @override
  String get tileSmallTip => 'Pratinjau kecil. Panel tengah menampilkan slide dalam ukuran kecil. Tayangan tetap sama.';

  @override
  String get tileMediumTip =>
      'Pratinjau sedang. Panel tengah menampilkan slide dalam ukuran sedang. Tayangan tetap sama.';

  @override
  String get tileLargeTip => 'Pratinjau besar. Panel tengah menampilkan slide dalam ukuran besar. Tayangan tetap sama.';

  @override
  String get livePrepareNextTip =>
      'Siapkan kartu ini. Kartu ini akan tayang saat Anda menekan Spasi. Pilih Batalkan persiapan untuk kembali ke urutan semula.';

  @override
  String livePrepareSlideTip(int n) {
    return 'Siapkan mulai slide $n. Saat Anda menekan Spasi, lagu mulai dari slide $n. Pilih Batalkan persiapan untuk kembali ke urutan semula.';
  }

  @override
  String get clipNewFileLiveTip =>
      'Tayangkan file baru. Mengganti file yang sedang tayang di layar dengan file yang disimpan. File yang sedang tayang berhenti.';

  @override
  String get clipPlaySavedTip =>
      'Tayangkan versi baru. Memutar file dengan awal, akhir, dan volume yang disimpan. Versi yang sedang tayang berhenti.';

  @override
  String get liveStartTip => 'Mulai. Menayangkan pilihan di samping tombol ini. Kosongkan semua menghilangkannya.';

  @override
  String get liveAdvanceTip => 'Lanjut. Menayangkan slide berikutnya di layar. Pilih slide sebelumnya untuk kembali.';

  @override
  String get liveRestoreTip =>
      'Tampilkan kembali. Menayangkan lagi slide yang sama, tidak maju ke slide berikutnya. Kosongkan semua menghilangkannya.';

  @override
  String liveEditNextTip(String key) {
    return 'Lanjut Live ($key). Menayangkan slide berikutnya di layar selagi Anda tetap di Edit. Kosongkan semua menghilangkannya.';
  }

  @override
  String get segControlTip =>
      'Kontrol segmen. Membuka pilihan hitung mundur, musik, logo, dan latar segmen ini. Layar tidak berubah sampai Anda memilih salah satu.';

  @override
  String get segPauseTimerTip =>
      'Jeda hitung mundur. Menahan hitung mundur di layar pada waktunya. Lanjutkan hitung mundur menjalankannya lagi.';

  @override
  String get segResumeTimerTip =>
      'Lanjutkan hitung mundur. Menjalankan lagi hitung mundur dari titik berhentinya. Jeda hitung mundur menahannya lagi.';

  @override
  String get segClockRecheckTip =>
      'Ikuti kembali jam komputer operator. Mengatur ulang hitung mundur dari jam komputer operator. Layar menampilkan waktu yang baru.';

  @override
  String get segRestartTimerTip =>
      'Ulangi hitung mundur. Mengembalikan hitung mundur ke waktu penuh di layar. Sisa waktu sebelumnya tidak disimpan.';

  @override
  String get segShowTimerTip =>
      'Tampilkan hitung mundur. Menampilkan lagi hitung mundur yang tersembunyi di layar. Sembunyikan hitung mundur menyembunyikannya.';

  @override
  String get segHideTimerTip =>
      'Sembunyikan hitung mundur. Menghilangkan hitung mundur dari layar. Tampilkan hitung mundur memunculkannya lagi.';

  @override
  String get segEndTimerTip =>
      'Hentikan hitung mundur. Menghentikan hitung mundur dan menghilangkannya dari layar. Ulangi hitung mundur memulainya lagi.';

  @override
  String get segStopMusicTip => 'Hentikan musik. Menghentikan musik segmen ini. Putar musik memulainya lagi.';

  @override
  String get segPlayMusicTip =>
      'Putar musik. Memutar musik yang disimpan untuk segmen ini. Hentikan musik menghentikannya.';

  @override
  String get segPreviousTrackTip =>
      'Lagu sebelumnya. Memutar lagu sebelum yang ini. Lagu berikutnya memutar lagu sesudahnya.';

  @override
  String get segNextTrackTip =>
      'Lagu berikutnya. Memutar lagu berikutnya dari musik segmen. Lagu sebelumnya memutar lagi lagu tadi.';

  @override
  String get segHideLogoTip => 'Sembunyikan logo. Menghilangkan logo dari layar. Tampilkan logo memunculkannya lagi.';

  @override
  String get segShowLogoTip => 'Tampilkan logo. Menampilkan logo segmen di layar. Sembunyikan logo menghilangkannya.';

  @override
  String get segHideBackgroundTip =>
      'Sembunyikan latar segmen. Menghilangkan latar segmen dari layar. Tampilkan latar segmen memunculkannya lagi.';

  @override
  String get segShowBackgroundTip =>
      'Tampilkan latar segmen. Menampilkan latar segmen di layar. Sembunyikan latar segmen menghilangkannya.';

  @override
  String get stageTimerStartTip => 'Mulai timer. Memulai hitung mundur di layar Stage. Akhiri timer menghentikannya.';

  @override
  String get stageTimerPauseTip => 'Jeda. Menahan timer Stage pada waktunya. Lanjutkan menjalankannya lagi.';

  @override
  String get stageTimerResumeTip =>
      'Lanjutkan. Menjalankan lagi timer Stage dari titik berhentinya. Jeda menahannya lagi.';

  @override
  String get stageTimerEndTip =>
      'Akhiri timer. Menghentikan timer Stage dan menghilangkannya dari layar Stage. Ctrl+Z mengembalikannya.';

  @override
  String get liveToolsTip => 'Alat Live. Membuka daftar alat Live. Layar tidak berubah.';

  @override
  String get liveMediaToolTip =>
      'Siapkan media. Membuka panel untuk menambah gambar atau video ke rundown. Layar tidak berubah.';

  @override
  String get propsToolTip =>
      'Nama pembicara atau pokok khotbah. Membuka pratinjau grafis. Pilih Tayangkan untuk menampilkannya di layar tujuan.';

  @override
  String get liveAudioTip =>
      'Audio. Membuka panel untuk memutar musik. Tidak ada yang diputar sampai Anda memilih memutarnya.';

  @override
  String liveAudioNowTip(String name) {
    return 'Audio · $name. Membuka panel audio. Suara tidak berubah.';
  }

  @override
  String get moreMessagesTip =>
      'Pesan lain. Membuka pesan Stage siap pakai lainnya. Pesan di Stage tetap sama sampai Anda memilih pesan lain.';

  @override
  String stageChipTip(String message) {
    return '$message. Menampilkan pesan ini di layar Stage menggantikan pesan yang ada. Kosongkan pesan Stage menghilangkannya.';
  }

  @override
  String get liveToolCloseTip => 'Tutup. Menutup panel alat ini. Tayangan di layar tetap.';

  @override
  String presetApplyTip(String name) {
    return 'Pakai $name hingga kartu berikutnya. Semua layar langsung memakai preset tampilan ini. Ctrl+Z mengembalikan preset tampilan sebelumnya.';
  }

  @override
  String presetPreviewTip(String name) {
    return 'Pratinjau $name. Menampilkan preset tampilan ini di pratinjau. Layar tidak berubah.';
  }

  @override
  String get previewLookTip => 'Pratinjau. Menampilkan preset tampilan ini di pratinjau. Layar tidak berubah.';

  @override
  String get stageLayoutMenuTip =>
      'Ganti tata letak Stage. Membuka tata letak Stage untuk output ini. Layar tidak berubah sampai Anda memilih salah satu.';

  @override
  String get stageFollowsBtnTip =>
      'Ikuti preset. Langsung memakai tata letak preset pada output Stage ini. Pilih tata letak untuk mengubahnya lagi.';

  @override
  String stageLayoutPickTip(String name) {
    return '$name. Langsung memakai tata letak ini pada output Stage ini. Ikuti preset kembali ke tata letak preset.';
  }

  @override
  String get presetAutoBtnTip =>
      'Ikuti kartu. Layar memakai preset tampilan dari kartu yang tayang. Ctrl+Z mengembalikan preset tampilan yang Anda pilih.';

  @override
  String get messageShowTip =>
      'Tampilkan. Menampilkan pesan yang diketik di layar Stage menggantikan pesan yang ada. Sembunyikan menghilangkannya.';

  @override
  String get messageHideTip => 'Sembunyikan. Menghilangkan pesan dari layar Stage. Anda dapat menampilkannya lagi.';

  @override
  String timerStartTip(String name) {
    return 'Mulai. Menjalankan timer $name di layar Stage. Jeda menahannya.';
  }

  @override
  String timerPauseTip(String name) {
    return 'Jeda. Menahan timer $name pada waktunya. Mulai menjalankannya lagi.';
  }

  @override
  String timerResetTip(String name) {
    return 'Reset $name. Mengembalikan timer ini ke awal. Ctrl+Z mengembalikan waktunya.';
  }

  @override
  String get timeLeftApplyTip =>
      'Terapkan. Mengatur sisa waktu timer sesuai waktu yang Anda ketik. Ctrl+Z mengembalikan waktu sebelumnya.';

  @override
  String get nextTrackTip => 'Lagu berikutnya. Memutar lagu berikutnya sekarang. Lagu yang sedang diputar berhenti.';

  @override
  String get audioStopTip => 'Hentikan. Menghentikan audio. Ctrl+Z memutar lagi trek itu dari awal.';

  @override
  String get chooseMusicTip =>
      'Pilih daftar musik. Membuka pilihan daftar musik. Musik baru terdengar setelah Anda menekan Putar.';

  @override
  String musicPickTip(String name) {
    return '$name. Memilih daftar trek audio ini. Tidak ada yang diputar sampai Anda menekan Putar.';
  }

  @override
  String get audioPlayTip =>
      'Putar. Memutar trek pertama dari daftar trek audio yang dipilih sekarang. Hentikan mengakhirinya.';

  @override
  String get webAccessConnectTip =>
      'Hubungkan. Masuk ke booth dengan ID akses dan kode akses ini. Layar tidak berubah.';

  @override
  String get webAccessConnectingTip => 'Menyambungkan… Menunggu booth menjawab. Layar tidak berubah.';

  @override
  String get editStageMessageTip =>
      'Edit pesan sebelum mengirim. Memasukkan pesan ini ke kotak teks agar Anda dapat mengubahnya. Pesan di Stage tetap sama sampai Anda memilih Tampilkan.';

  @override
  String get outputLayoutTip =>
      'Tata letak. Membuka editor tata letak untuk kartu ini. Tidak ada yang berubah sampai Anda menyimpan.';

  @override
  String get layoutEditCardTip =>
      'Atur tata letak. Membuka editor tata letak untuk kartu ini. Tidak ada yang berubah sampai Anda menyimpan.';

  @override
  String get outputLayoutMenuTip =>
      'Tata letak. Membuka menu untuk mengatur tata letak kartu ini. Tidak ada yang berubah sampai Anda menyimpan.';

  @override
  String get inspectorAppearanceTip =>
      'Atur tata letak. Membuka menu untuk mengatur tata letak kartu ini atau preset yang dipakainya. Tidak ada yang berubah sampai Anda menyimpan.';

  @override
  String get layoutOpenTip =>
      'Atur tata letak kartu ini. Membuka editor tata letak hanya untuk kartu ini. Tidak ada yang berubah sampai Anda menyimpan.';

  @override
  String layoutEditPresetTip(String name) {
    return 'Edit preset “$name”. Membuka editor preset. Jika disimpan, semua kartu yang memakai preset ini ikut berubah.';
  }

  @override
  String get retrySaveTip =>
      'Coba simpan lagi. Mengirim ulang perubahan Anda yang belum tersimpan ke booth. Tidak ada hal lain yang berubah.';

  @override
  String get useBoothVersionTip =>
      'Pakai versi booth… Bertanya dulu. Lalu perubahan Anda diganti dengan versi dari booth.';

  @override
  String get useMyVersionTip =>
      'Pakai versi saya… Bertanya dulu, lalu mengganti versi di booth dengan versi Anda. Presentasi yang sedang tayang langsung berubah di layar.';

  @override
  String get createSongTip =>
      'Buat lagu. Membuka formulir lagu baru. Tidak ada yang tersimpan sampai Anda menyimpan lagu itu.';

  @override
  String get cancelDraftTip =>
      'Batal. Membuang draf Anda dan menampilkan lagi lirik yang tersimpan. Layar tidak berubah.';

  @override
  String get liveLyricsApplyTip =>
      'Terapkan ke Live. Menyimpan perubahan dan langsung memperbarui layar. Untuk mengembalikannya, ubah lagi kata-katanya.';

  @override
  String get liveLyricsSaveTip => 'Simpan perubahan. Menyimpan perubahan pada lagu. Layar tidak berubah.';

  @override
  String get keepChangeTip =>
      'Pakai perubahan saya. Menyimpan hasil edit Anda seperti yang Anda ketik. Lagu memakai kata-kata yang baru.';

  @override
  String get putBackTip =>
      'Pulihkan kata semula. Mengembalikan kata-kata lama ke dalam lirik. Hasil edit Anda pada kata itu hilang.';

  @override
  String get acceptSuggestionTip =>
      'Terima. Mengganti kata bergaris bawah dengan saran. Urungkan koreksi mengembalikan kata yang lama.';

  @override
  String get keepTypedTip =>
      'Pakai teks saya. Mempertahankan ejaan Anda dan menghentikan saran untuk kata ini. Lirik tidak berubah.';

  @override
  String get undoSpellingTip => 'Urungkan koreksi. Mengembalikan kata yang semula ada. Kata ini tidak dikoreksi lagi.';

  @override
  String jumpSlideTip(int n) {
    return 'slide $n. Menampilkan slide $n di editor. Kata-kata tidak berubah.';
  }

  @override
  String get checkSlideBreaksTip =>
      'Periksa penggalan slide. Memeriksa bagaimana lirik terbagi menjadi slide. Usulan ditampilkan dulu, dan Anda memilih mana yang diterima.';

  @override
  String get addTranslationTip => 'Tambah terjemahan. Membuka panel bahasa untuk lagu ini. Layar tidak berubah.';

  @override
  String get lyricReviewCloseTip => 'Tutup hasil. Menyembunyikan hasil ini. Lirik tidak berubah.';

  @override
  String get closeLyricsTip =>
      'Tutup. Menutup editor. Kata-kata Anda disimpan, atau Anda ditanya dulu sebelum dibuang.';

  @override
  String get useBoothLyricsTip =>
      'Pakai versi booth… Memuat versi booth untuk lirik ini. Bertanya dulu jika ada kata yang belum disimpan.';

  @override
  String get insertSlideTip =>
      'Sisipkan slide. Menambahkan slide baru berisi kata-kata ini setelah slide saat ini. Layar tidak berubah.';

  @override
  String get addRundownTip =>
      'Tambah rundown. Membuka formulir untuk memulai rundown kosong atau memakai templat. Tidak ada yang dibuat sampai Anda memilih Buat rundown.';

  @override
  String get addTemplateTip =>
      'Tambah templat. Membuka formulir untuk templat baru. Tidak ada yang dibuat sampai Anda memilih Buat templat.';

  @override
  String get templateDetailsTip =>
      'Detail templat. Membuka nama dan durasi kartu pada templat ini. Tidak ada yang berubah sampai Anda menyimpan.';

  @override
  String get serviceDetailsTip =>
      'Detail ibadah. Membuka nama, tanggal, dan jam pada rundown ini. Tidak ada yang berubah sampai Anda menyimpan.';

  @override
  String get skipDurationTip =>
      'Abaikan durasi ini. Membuang durasi yang Anda isi untuk kartu yang sudah dihapus atau dikunci. Rundown yang tersimpan tidak berubah.';

  @override
  String get dayBackTip =>
      'Hari sebelumnya. Memundurkan tanggal satu hari. Belum ada yang tersimpan sampai Anda menyimpan formulir.';

  @override
  String get dayNextTip =>
      'Hari berikutnya. Memajukan tanggal satu hari. Belum ada yang tersimpan sampai Anda menyimpan formulir.';

  @override
  String get saveDurationsTip =>
      'Simpan durasi. Menyimpan waktu rencana setiap kartu. Anda bisa mengubah waktunya lagi nanti.';

  @override
  String get saveDetailsTip =>
      'Simpan perubahan. Menyimpan detail rundown atau templat ini. Anda bisa mengubahnya lagi nanti.';

  @override
  String get createTemplateTip => 'Buat templat. Menyimpan templat baru. Tidak ada rundown yang berubah.';

  @override
  String get createRundownTip => 'Buat rundown. Menyimpan rundown baru. Layar tidak berubah.';

  @override
  String stageTimerTip(String name) {
    return 'Timer Stage. Membuka pengaturan timer Stage untuk “$name”. Tidak ada yang berubah sampai Anda menyimpan.';
  }

  @override
  String get removeTimerTip =>
      'Hapus timer. Menghapus timer Stage dari segmen ini. Timer yang sedang berjalan tidak berubah.';

  @override
  String get saveTimerTip =>
      'Simpan timer. Menyimpan timer Stage untuk segmen ini. Timer yang sedang berjalan tidak berubah.';

  @override
  String get fixTitleTip =>
      'Perbaiki judul. Memindahkan kursor ke judul ini di daftar yang ditempel. Belum ada yang ditambahkan.';

  @override
  String get createSongFromTitleTip =>
      'Buat lagu. Membuka formulir lagu baru dengan judul ini. Setelah Anda menyimpannya, lagu masuk ke Pustaka.';

  @override
  String get chooseVersionTip =>
      'Pilih versi lagu. Menampilkan versi lagu ini di Pustaka. Versi yang Anda pilih masuk ke segmen.';

  @override
  String setlistAddTip(int count, String segment) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count lagu', one: 'satu lagu');
    return 'Tambah $_temp0 ke $segment. Menambahkan lagu yang cocok ke segmen. Judul yang tidak cocok tetap ada di daftar.';
  }

  @override
  String addToSegmentWaitTip(String segment) {
    return 'Tambah ke $segment. Menambahkan lagu yang cocok ke segmen. Tombol ini aktif jika ada minimal satu lagu yang cocok.';
  }

  @override
  String get openInLiveTip =>
      'Buka di Live. Membuka rundown ini di Live. Tidak ada slide yang ditayangkan, jadi layar tidak berubah.';

  @override
  String get keepRundownTip =>
      'Tetap simpan. Menghapus permintaan untuk menghapus rundown. Rundown tetap seperti semula.';

  @override
  String get deleteRundownTip =>
      'Hapus rundown. Menghapus rundown ini setelah Anda mengonfirmasi. Tindakan ini tidak bisa diurungkan.';

  @override
  String segmentMediaTip(String name) {
    return 'Musik, latar & hitung mundur. Membuka pengaturan “$name”, termasuk logo dan waktu slide. Tidak ada yang berubah sampai Anda menyimpan.';
  }

  @override
  String addToSegmentOpenTip(String segment) {
    return 'Tambah ke $segment. Membuka Pustaka untuk segmen ini. Tidak ada yang ditambahkan sampai Anda memilih.';
  }

  @override
  String layoutBackTip(String name) {
    return '$name. Kembali ke layar sebelumnya. Bertanya dulu jika ada perubahan tata letak yang belum disimpan.';
  }

  @override
  String get undoDisplayTip =>
      'Urungkan perubahan tampilan. Membatalkan perubahan terakhir pada tata letak ini. Belum ada yang tersimpan sampai Anda memilih Simpan ke kartu.';

  @override
  String get layoutRedoTip =>
      'Ulangi perubahan. Menerapkan lagi perubahan yang tadi Anda urungkan. Belum ada yang tersimpan sampai Anda memilih Simpan ke kartu.';

  @override
  String get layoutSaveTip =>
      'Simpan ke kartu. Menyimpan tata letak ini hanya untuk kartu ini. Slide yang sedang tayang berubah saat Anda memilihnya lagi.';

  @override
  String get layoutKeepTip =>
      'Lanjut mengedit. Menutup pertanyaan ini dan kembali ke editor tata letak. Tidak ada yang berubah.';

  @override
  String get layoutDiscardTip =>
      'Buang perubahan. Menutup editor tata letak tanpa menyimpan. Perubahan tata letak Anda hilang.';

  @override
  String get audienceEditTip =>
      'Layar jemaat. Beralih ke tata letak layar jemaat di editor ini. Perubahan Anda tetap ada di draf.';

  @override
  String get stageEditTip => 'Stage. Beralih ke tata letak Stage di editor ini. Perubahan Anda tetap ada di draf.';

  @override
  String get applyLayoutTip =>
      'Terapkan. Menyimpan tata letak untuk kartu ini dan menutup editor. Slide yang sedang tayang berubah saat Anda memilihnya lagi.';

  @override
  String get addContentTip =>
      'Tambah isi. Membuka Pustaka untuk memilih isi yang akan ditambahkan ke segmen ini. Tidak ada yang ditambahkan sampai Anda memilih.';

  @override
  String get reloadPresetsTip =>
      'Muat ulang preset tampilan. Memuat ulang daftar preset tampilan dari booth. Tidak ada yang berubah.';

  @override
  String get selectAllCardsTip =>
      'Pilih semua. Memilih semua kartu yang bisa Anda ubah. Tidak ada yang berubah sampai Anda memilih tindakan.';

  @override
  String get deselectAllCardsTip => 'Batal pilih semua. Mengosongkan pilihan. Kartu tidak berubah.';

  @override
  String copyLayoutTip(String title) {
    return 'Salin tata letak dari $title. Bertanya dulu, lalu mengganti tata letak kartu lain yang dipilih. Ctrl+Z mengembalikan tata letak yang lama.';
  }

  @override
  String get pickSongTip =>
      'Pilih lagu. Membuka daftar lagu untuk kartu pengganti ini. Kartu tidak berubah sampai Anda memilih lagu.';

  @override
  String get verseLayoutTip =>
      'Atur ayat. Membuka editor tata letak untuk ayat ini. Tidak ada yang berubah sampai Anda menyimpan.';

  @override
  String get replaceFileTip =>
      'Ganti file. Membuka pustaka media. File yang Anda pilih langsung menggantikan file kartu ini, dan langkah ini tidak dapat diurungkan.';

  @override
  String get editLyricsTip =>
      'Ubah lirik. Membuka lirik lagu ini untuk diedit. Perubahan pada slide yang sedang tayang belum tampil sampai Anda memilih Terapkan ke Live.';

  @override
  String get editLiturgyTip =>
      'Ubah liturgi. Membuka liturgi ini untuk diedit. Jika sedang tayang, layar ikut berubah saat Anda mengetik.';

  @override
  String get editSlidesTip =>
      'Ubah slide. Membuka slide kartu ini untuk diedit. Jika slide sedang tayang, layar ikut berubah saat Anda mengetik.';

  @override
  String get chooseBackgroundTip =>
      'Pilih latar untuk kartu ini. Membuka pustaka media untuk memilih latar. Kartu berubah hanya setelah Anda memilih.';

  @override
  String get restoreBackgroundTip =>
      'Pulihkan latar bawaan. Menghapus latar yang Anda pilih untuk kartu ini. Pilih lagi latar itu untuk mengembalikannya.';

  @override
  String get editPowerPointTip =>
      'Edit PowerPoint. Membuka slide file ini di editor. Tidak ada yang berubah sampai Anda menyimpan.';

  @override
  String get reviewFileTip =>
      'Periksa file. Membuka slide file ini untuk diperiksa. Tidak ada yang berubah sampai Anda menyimpan.';

  @override
  String get prepareGraphicTip => 'Siapkan pokok khotbah. Membuka draf grafis untuk kartu ini. Layar tidak berubah.';

  @override
  String get editInTemplateTip =>
      'Ubah di templat. Membuka templat asal rundown ini. Tidak ada yang berubah sampai Anda menyimpan.';

  @override
  String get openReferenceTip => 'Buka rujukan. Memilih kartu yang dirujuk kartu ini. Tidak ada yang berubah.';

  @override
  String get arrangeVideosTip =>
      'Susun slide & video. Membuka panel untuk mengatur urutan slide dan video pada deck ini. Setiap perpindahan langsung tersimpan, dan Urungkan membatalkannya.';

  @override
  String get arrangeSlidesTip =>
      'Susun slide. Membuka panel untuk mengubah urutan slide. Setiap perpindahan langsung tersimpan, dan Urungkan membatalkannya.';

  @override
  String get createLiturgyTip =>
      'Buat liturgi. Membuka formulir liturgi baru. Tidak ada yang tersimpan sampai Anda menyimpannya.';

  @override
  String get importDeckTip => 'Impor PDF atau PowerPoint… Membuka pemilih file. File asli tidak berubah.';

  @override
  String get pasteSongListTip =>
      'Tempel daftar lagu. Membuka panel untuk menempel judul dan mencocokkannya dengan lagu di Pustaka. Tidak ada yang ditambahkan sampai Anda menambahkan lagunya.';

  @override
  String get driveDeckTip =>
      'Impor dari Google Drive. Membuka Google Drive untuk memilih file presentasi. File asli tidak berubah.';

  @override
  String get imageSlidesTip =>
      'Slide dari gambar. Membuka panel untuk memilih gambar dan membuat presentasi baru. Tidak ada yang dibuat sampai Anda mengonfirmasi.';

  @override
  String get canvaImportTip =>
      'Impor dari Canva. Membuka Canva untuk memilih desain yang diimpor sebagai presentasi. Desain Canva Anda tidak berubah.';

  @override
  String get canvaRunTip =>
      'Canva. Membuka impor Canva untuk menampilkan kemajuan atau hasilnya. Tidak ada yang berubah.';

  @override
  String get laptopCardTip =>
      'Laptop pembicara. Menambahkan kartu ke segmen ini yang menampilkan layar laptop pembicara. Layar tidak berubah.';

  @override
  String get uploadMediaCardTip =>
      'Impor file… Mengunggah gambar atau video dari browser ini sebagai kartu Media baru di segmen ini. File asli tetap ada di komputer Anda.';

  @override
  String get uploadBackgroundTip =>
      'Impor latar. Mengunggah gambar atau video dari browser ini ke pustaka media. Tidak ada kartu yang berubah.';

  @override
  String get importFileTip =>
      'Impor file… Membuka pemilih file dan menyalin file ke pustaka media. File asli tetap di tempatnya.';

  @override
  String get importBackgroundTip =>
      'Impor latar. Membuka pemilih file dan menyalin file ke pustaka media. File asli tetap di tempatnya.';

  @override
  String get canvaMediaTip =>
      'Media dari Canva. Membuka Canva untuk memilih gambar atau video. File disalin ke pustaka media.';

  @override
  String get driveMediaTip =>
      'Impor dari Google Drive. Membuka Google Drive untuk memilih gambar atau video. File disalin ke pustaka media.';

  @override
  String get tabAllTip => 'Semua. Menampilkan semua jenis isi di daftar. Tidak ada yang berubah.';

  @override
  String get tabSongsTip => 'Lagu. Hanya menampilkan lagu di daftar. Tidak ada yang berubah.';

  @override
  String get tabLiturgyTip => 'Liturgi. Hanya menampilkan liturgi di daftar. Tidak ada yang berubah.';

  @override
  String get tabScriptureTip => 'Ayat Alkitab. Hanya menampilkan bacaan Alkitab di daftar. Tidak ada yang berubah.';

  @override
  String get tabTextTip => 'Teks. Hanya menampilkan kartu teks di daftar. Tidak ada yang berubah.';

  @override
  String get tabPresentationsTip => 'Presentasi. Hanya menampilkan presentasi di daftar. Tidak ada yang berubah.';

  @override
  String get tabMediaTip => 'Gambar dan video. Hanya menampilkan gambar dan video di daftar. Tidak ada yang berubah.';

  @override
  String get tabBackgroundsTip =>
      'Latar. Hanya menampilkan latar, bawaan dan file Anda sendiri. Tampilan layar tidak berubah.';

  @override
  String get tabPostersTip => 'Poster & video. Hanya menampilkan poster dan video di daftar. Tidak ada yang berubah.';

  @override
  String get addMediaTip =>
      'Tambah media… Membuka pemilih file dan menyalin file ke pustaka media. File asli tetap di tempatnya.';

  @override
  String get retryPreviewTip => 'Muat ulang. Mencoba memuat lagi pratinjau file ini. File tidak berubah.';

  @override
  String get showMatchesTip => 'Lihat hasil. Menampilkan hasil dari semua koleksi. Tidak ada yang berubah.';

  @override
  String get showBackgroundsTip => 'Latar. Beralih ke daftar latar. Tidak ada yang berubah.';

  @override
  String get showPostersTip => 'Poster & video. Beralih ke daftar poster dan video. Tidak ada yang berubah.';

  @override
  String get reloadMediaTip =>
      'Muat ulang pustaka media. Membaca ulang daftar gambar dan video. File Anda tidak berubah.';

  @override
  String get loadingPreviewTip => 'Memuat pratinjau… Mengambil pratinjau file ini. Tidak ada yang berubah.';

  @override
  String get saveCollectionTip =>
      'Simpan koleksi. Memasukkan file ini ke koleksi yang Anda beri nama. File itu sendiri tidak berubah.';

  @override
  String get addSegmentTip =>
      'Tambah segmen. Membuka kolom nama untuk segmen baru. Tidak ada yang ditambahkan sampai Anda memilih Tambah.';

  @override
  String get addSegmentNowTip =>
      'Tambah. Menambahkan segmen dengan nama ini di bagian akhir. Ctrl+Z menghapusnya lagi.';

  @override
  String segmentMenuTip(String name) {
    return 'Tindakan untuk $name. Membuka menu untuk mengganti nama, mengatur musik, latar, dan timer Stage, menggeser, atau menghapus segmen ini. Tidak ada yang berubah sampai Anda memilih tindakan.';
  }

  @override
  String emptySegmentTip(String name) {
    return 'Tindakan untuk $name. Membuka menu segmen kosong ini. Tayangan tidak berubah.';
  }

  @override
  String get renameSegmentTip =>
      'Ganti nama. Anda bisa mengetik nama baru untuk segmen ini. Ctrl+Z mengembalikan nama yang lama.';

  @override
  String get stageTimerMenuTip =>
      'Atur timer Stage. Membuka pengaturan timer Stage untuk segmen ini. Tidak ada yang berubah sampai Anda menyimpan.';

  @override
  String get segmentUpTip =>
      'Geser ke atas. Memindahkan segmen ini satu tempat ke atas di rundown. Ctrl+Z memindahkannya kembali.';

  @override
  String get segmentDownTip =>
      'Geser ke bawah. Memindahkan segmen ini satu tempat ke bawah di rundown. Ctrl+Z memindahkannya kembali.';

  @override
  String get clipMotionTip => 'Putar pratinjau. Memutar klip di sini tanpa suara. Layar tidak berubah.';

  @override
  String get clipEnlargeTip => 'Perbesar pratinjau. Menampilkan gambar yang lebih besar di sini. Layar tidak berubah.';

  @override
  String get deckBackListTip =>
      'Kembali ke daftar presentasi. Menampilkan daftar presentasi lagi. Tidak ada yang berubah.';

  @override
  String get deckViewerCloseTip =>
      'Kembali ke slide. Menutup tampilan ini dan kembali ke daftar slide. Layar tidak berubah.';

  @override
  String get deckEditTextTip =>
      'Edit teks. Menampilkan teks kotak ini agar Anda bisa memperbaikinya. Belum ada yang berubah sampai Anda mengetik.';

  @override
  String get deckAddTextTip =>
      'Kotak teks. Menambahkan kotak teks ke slide ini dan menyimpannya di PPTX. Urungkan menghapusnya.';

  @override
  String get deckAddRectTip =>
      'Tambah persegi panjang. Menambahkan persegi panjang ke slide ini dan menyimpannya di PPTX. Urungkan menghapusnya.';

  @override
  String get deckRestoreObjectTip =>
      'Pulihkan posisi dan ukuran. Mengembalikan objek ini ke posisi dan ukurannya di file. Urungkan membatalkannya.';

  @override
  String get previewRetryTip => 'Coba lagi. Memuat pratinjau sekali lagi. Hal lain tidak berubah.';

  @override
  String imageRowTip(String name) {
    return '$name. Memilih atau membatalkan pilihan gambar ini. Gambar baru masuk setelah Anda menekan Pilih gambar.';
  }

  @override
  String get imagePickTip =>
      'Pilih gambar. Menambahkan gambar yang Anda pilih ke presentasi baru ini. Belum ada yang disimpan sampai Anda menekan Buat presentasi.';

  @override
  String get imageDriveTip =>
      'Impor dari Google Drive. Menambahkan gambar dari Google Drive ke presentasi baru ini. Belum ada yang disimpan sampai Anda menekan Buat presentasi.';

  @override
  String slideEarlierNewTip(String name) {
    return 'Pindah ke atas · $name. Memindahkan slide ini satu tempat ke atas. Belum ada yang disimpan sampai Anda menekan Buat presentasi.';
  }

  @override
  String slideEarlierSavedTip(String name) {
    return 'Pindah ke atas · $name. Memindahkan slide ini satu tempat ke atas di semua kartu yang memakai presentasi ini. Urungkan mengembalikannya.';
  }

  @override
  String slideLaterNewTip(String name) {
    return 'Pindah ke bawah · $name. Memindahkan slide ini satu tempat ke bawah. Belum ada yang disimpan sampai Anda menekan Buat presentasi.';
  }

  @override
  String slideLaterSavedTip(String name) {
    return 'Pindah ke bawah · $name. Memindahkan slide ini satu tempat ke bawah di semua kartu yang memakai presentasi ini. Urungkan mengembalikannya.';
  }

  @override
  String imageRemoveTip(String name) {
    return 'Keluarkan $name. Mengeluarkan gambar ini dari presentasi baru. File gambar tidak dihapus.';
  }

  @override
  String get imageDeckCancelTip => 'Batal. Menutup jendela ini tanpa membuat presentasi. Tidak ada yang disimpan.';

  @override
  String get imageDeckSaveTip =>
      'Buat presentasi. Menyimpan gambar-gambar ini sebagai presentasi baru di pustaka. Layar tidak berubah.';

  @override
  String deckPageTip(String n) {
    return 'Halaman $n. Menampilkan halaman $n dari file. Layar tidak berubah.';
  }

  @override
  String get deckRestoreParagraphTip =>
      'Kembalikan paragraf asli. Memulihkan teks dari file PPTX. Koreksi Anda untuk paragraf ini hilang.';

  @override
  String get deckBackCurrentTip =>
      'Kembali ke file saat ini. Keluar dari perbandingan dan menampilkan file yang sekarang ada di kartu. Tidak ada file yang diganti.';

  @override
  String get deckReplaceFileTip =>
      'Ganti file. Meminta Anda memilih file, lalu kartu ini memakainya. Layar tidak berubah.';

  @override
  String get deckReviewCloseTip =>
      'Tutup. Menutup jendela ini setelah perubahan Anda tersimpan. Bertanya dulu jika penyimpanan gagal.';

  @override
  String get deckUploadTip =>
      'Impor presentasi. Meminta Anda memilih file PDF atau PPTX dan menambahkannya ke segmen ini. Layar tidak berubah.';

  @override
  String get deckPickAnotherTip =>
      'Ganti file presentasi. Meminta file PDF atau PPTX lain untuk kartu ini. Letak dan judul kartu tetap sama.';

  @override
  String get deckPickRetryTip =>
      'Pilih presentasi. Meminta file PDF atau PPTX untuk kartu ini. Letak dan judul kartu tetap sama.';

  @override
  String get deckVideoImportTip =>
      'Impor video… Menyalin video dari komputer ini ke pustaka media. Kartu belum berubah sampai Anda menempatkan video itu.';

  @override
  String get deckVideoCanvaTip =>
      'Impor dari Canva. Menyalin video dari Canva ke pustaka media. Kartu belum berubah sampai Anda menempatkan video itu.';

  @override
  String get deckVideoCanvaMediaTip =>
      'Media dari Canva. Menyalin video dari Canva ke pustaka media. Kartu belum berubah sampai Anda menempatkan video itu.';

  @override
  String get deckVideoDriveTip =>
      'Impor dari Google Drive. Menyalin video dari Google Drive ke pustaka media. Kartu belum berubah sampai Anda menempatkan video itu.';

  @override
  String get deckVideoReloadTip => 'Muat ulang. Memuat daftar video sekali lagi. Hal lain tidak berubah.';

  @override
  String deckVideoRemoveTip(String name) {
    return 'Hapus $name. Mengeluarkan video ini dari kartu. File tetap ada di pustaka media. Urungkan mengembalikannya.';
  }

  @override
  String get deckVideoEarlierTip =>
      'Pindah lebih awal. Memindahkan slide atau video yang dipilih satu tempat lebih awal dan langsung menyimpannya. Urungkan mengembalikannya.';

  @override
  String get deckVideoLaterTip =>
      'Pindah lebih akhir. Memindahkan slide atau video yang dipilih satu tempat lebih akhir dan langsung menyimpannya. Urungkan mengembalikannya.';

  @override
  String libraryUsesTip(String label) {
    return '$label. Membuka daftar kartu yang memakai item ini. Layar tidak berubah.';
  }

  @override
  String libraryOpenUseTip(String name, String segment) {
    return 'Buka $name di $segment. Menuju kartu ini di rundown-nya. Layar tidak berubah.';
  }

  @override
  String libraryAddMenuTip(String label) {
    return '$label. Membuka daftar rundown dan segmen. Belum ada yang ditambahkan sampai Anda memilih salah satu.';
  }

  @override
  String libraryAddToTip(String segment) {
    return 'Tambah ke $segment. Menambahkannya sebagai kartu di segmen ini. Layar tidak berubah.';
  }

  @override
  String get readingGoTextTip =>
      'Ke teks slide. Menuju bagian ini di kotak teks agar Anda bisa mengeditnya. Belum ada yang berubah sampai Anda mengetik.';

  @override
  String get readingBothScreensTip => 'Kembali ke dua layar. Kembali ke pratinjau kedua layar. Layar tidak berubah.';

  @override
  String get readingBackSlidesTip => 'Kembali ke slide. Kembali ke daftar slide. Layar tidak berubah.';

  @override
  String get lyricEnlargeTip =>
      'Perbesar satu layar. Menampilkan pratinjau satu layar dengan ukuran lebih besar di sini. Layar tidak berubah.';

  @override
  String get readingSaveCardTip =>
      'Simpan ke kartu. Menyimpan bacaan di pustaka dan memakainya di kartu ini. Layar tidak berubah.';

  @override
  String get readingSaveChangesTip =>
      'Simpan perubahan. Menyimpan bacaan di pustaka. Kartu yang memakainya mendapat teks baru. Bacaan tidak bisa disimpan selagi tayang di layar.';

  @override
  String get readingSaveLibraryTip => 'Simpan ke pustaka. Menyimpan bacaan ini di pustaka. Layar tidak berubah.';

  @override
  String readingAddTip(String segment) {
    return 'Tambah ke $segment. Menyimpan bacaan ini di pustaka dan menambahkannya sebagai kartu di $segment. Layar tidak berubah.';
  }

  @override
  String get lyricPasteCancelTip => 'Batal. Menutup kotak tempel tanpa memakai teksnya. Tidak ada yang disimpan.';

  @override
  String get lyricPasteApplyTip =>
      'Terapkan. Memasukkan baris yang ditempel ke bahasa ini. Belum ada yang disimpan sampai Anda menekan Simpan perubahan.';

  @override
  String lyricPasteTip(String label) {
    return 'Tempel lirik · $label. Membuka kotak untuk menempel baris lirik bahasa ini. Belum ada yang berubah sampai Anda menekan Terapkan.';
  }

  @override
  String get lyricAddLanguageTip =>
      'Tambah bahasa. Menambah kolom untuk bahasa lain dan membuka kotak tempel. Belum ada yang disimpan sampai Anda menekan Simpan perubahan.';

  @override
  String get lyricFindGapTip => 'Ke baris kosong. Menuju baris kosong berikutnya di lirik. Tidak ada yang berubah.';

  @override
  String get lyricSaveTip =>
      'Simpan perubahan. Menyimpan lirik semua bahasa di pustaka lagu. Lirik tidak bisa disimpan selagi lagu tayang di layar.';

  @override
  String get refineTip =>
      'Olah lirik. Memeriksa ejaan, reff, dan pembagian lirik per slide. Lirik berubah hanya jika Anda menerima saran.';

  @override
  String get lyricOptionsTip =>
      'Pilihan olah lirik. Periksa kata dan ejaan atau bagi lirik per slide. Lirik berubah hanya jika Anda menerima saran.';

  @override
  String get lyricReviewCancelTip =>
      'Batalkan pemeriksaan. Menghentikan pemeriksaan lirik. Lirik tetap seperti semula.';

  @override
  String get lyricReviewPrevTip => 'Saran sebelumnya. Menampilkan saran sebelumnya. Lirik tidak berubah.';

  @override
  String get lyricReviewNextTip => 'Saran berikutnya. Menampilkan saran berikutnya. Lirik tidak berubah.';

  @override
  String get lyricSuggestionsCloseTip =>
      'Tutup hasil. Menutup daftar saran. Saran yang tidak Anda terima tidak dipakai.';

  @override
  String get clipReplaceTip =>
      'Ganti file. Membuka daftar media untuk memilih file lain bagi kartu ini. Layar tidak berubah.';

  @override
  String get clipAudioTip =>
      'Audio. Menampilkan atau menyembunyikan pengaturan volume dan pemudaran. Belum ada yang berubah sampai Anda menekan Terapkan ke kartu.';

  @override
  String get clipGoStartTip => 'Ke awal klip. Memindahkan pratinjau ke titik awal yang Anda atur. Klip tidak berubah.';

  @override
  String get clipGoEndTip => 'Ke akhir klip. Memindahkan pratinjau ke titik akhir yang Anda atur. Klip tidak berubah.';

  @override
  String clipPlayTip(String name) {
    return '$name. Memutar bagian yang dipilih di sini tanpa suara. Layar tidak berubah.';
  }

  @override
  String get clipPauseTip => 'Jeda. Menghentikan pratinjau tanpa suara di sini. Layar tidak berubah.';

  @override
  String get clipCancelTip => 'Batal. Menutup jendela ini. Bertanya dulu jika Anda mengubah pemutaran.';

  @override
  String get clipApplyTip =>
      'Terapkan ke kartu. Menyimpan pengaturan pemutaran ini di kartu dan menutup jendela. Anda bisa mengubahnya lagi kapan saja.';

  @override
  String get clipTimingCancelTip => 'Batal. Menutup pengaturan waktu tanpa menyimpan. Kartu tidak berubah.';

  @override
  String get clipTimingApplyTip =>
      'Terapkan ke kartu. Menyimpan waktu ini di kartu. Anda bisa mengubahnya lagi kapan saja.';

  @override
  String get pasteCancelTip =>
      'Batal. Menutup jendela ini tanpa menyimpan. Bertanya dulu jika Anda sudah mengetik sesuatu.';

  @override
  String pasteAddTip(String segment) {
    return 'Tambah ke $segment. Menambahkan teks Anda sebagai kartu di $segment. Layar tidak berubah.';
  }

  @override
  String get pastePagesTip => 'Pratinjau slide. Menampilkan bagaimana lagu terbagi menjadi slide. Layar tidak berubah.';

  @override
  String get pasteSettingsTip =>
      'Pengaturan lirik. Menampilkan atau menyembunyikan pengaturan pembagian lirik menjadi slide. Layar tidak berubah.';

  @override
  String pasteLinesTip(String name) {
    return '$name. Mengatur jumlah baris di setiap slide. Pratinjau berubah dan belum ada yang disimpan.';
  }

  @override
  String get pasteRestoreTip =>
      'Kembalikan lirik awal. Memulihkan lirik seperti saat pertama Anda menempelnya. Perubahan Anda di jendela ini hilang.';

  @override
  String pasteGoLineTip(int line) {
    return 'Buka baris $line. Memilih baris itu di lirik. Tidak ada yang berubah.';
  }

  @override
  String pasteAddSongTip(String segment) {
    return 'Tambah ke $segment. Menyimpan lagu di pustaka dan menambahkannya sebagai kartu di $segment. Layar tidak berubah.';
  }

  @override
  String get pasteOpenSongTip =>
      'Ubah lirik. Melanjutkan dengan lagu yang sudah tersimpan di pustaka. Layar tidak berubah.';

  @override
  String pasteSaveSongTip(String library) {
    return 'Simpan di $library. Menyimpan lagu baru di pustaka itu dan menutup jendela ini. Layar tidak berubah.';
  }

  @override
  String get pasteLyricsTip => 'Lirik. Kembali ke teks lirik. Tidak ada yang berubah.';

  @override
  String get segSafeTip =>
      'Area aman. Menampilkan atau menyembunyikan bingkai area aman di pratinjau. Layar tidak berubah.';

  @override
  String get segSamplePrevTip =>
      'Contoh sebelumnya. Menampilkan kartu contoh sebelumnya di pratinjau. Layar tidak berubah.';

  @override
  String get segSampleNextTip =>
      'Contoh berikutnya. Menampilkan kartu contoh berikutnya di pratinjau. Layar tidak berubah.';

  @override
  String get segPositionResetTip =>
      'Atur ulang posisi dan ukuran. Mengembalikan kotak ini ke posisi dan ukuran bawaan. Belum ada yang disimpan sampai Anda menyimpan segmen.';

  @override
  String get segReloadTip => 'Muat ulang pustaka media. Memuat daftar file sekali lagi. Tidak ada yang dihapus.';

  @override
  String get segImportMusicTip =>
      'Tambah audio. Menyalin file audio pilihan Anda ke pustaka media dan menambahkannya ke segmen ini. Belum ada yang disimpan sampai Anda menyimpan segmen.';

  @override
  String segFollowTip(String name) {
    return 'Ikuti waktu segmen. Membuat $name mengikuti waktu segmen. Belum ada yang disimpan sampai Anda menyimpan segmen.';
  }

  @override
  String segFollowUndoTip(String name) {
    return 'Urungkan. Membatalkan pilihan mengikuti waktu segmen untuk $name. Belum ada yang disimpan.';
  }

  @override
  String segTrackUpTip(String name) {
    return 'Pindahkan $name ke atas. Memindahkannya satu tempat ke atas di daftar musik. Belum ada yang disimpan sampai Anda menyimpan segmen.';
  }

  @override
  String segTrackDownTip(String name) {
    return 'Pindahkan $name ke bawah. Memindahkannya satu tempat ke bawah di daftar musik. Belum ada yang disimpan sampai Anda menyimpan segmen.';
  }

  @override
  String removeTrackTip(String name) {
    return 'Hapus $name. Mengeluarkan lagu ini dari daftar musik. File tetap ada di pustaka media. Belum ada yang disimpan sampai Anda menyimpan segmen.';
  }

  @override
  String get segReviewTimeTip => 'Lihat hitung mundur. Menampilkan hitung mundur di pratinjau. Layar tidak berubah.';

  @override
  String get segReviewEndTip => 'Lihat pesan akhir. Menampilkan pesan akhir di pratinjau. Layar tidak berubah.';

  @override
  String get segDiscardTip =>
      'Buang perubahan. Menutup penyunting dan membuang perubahan Anda. Ini tidak bisa diurungkan.';

  @override
  String get segKeepTip => 'Lanjut menyunting. Kembali ke penyunting. Perubahan Anda tetap ada.';

  @override
  String get segRestoreTip =>
      'Kembalikan pengaturan segmen yang tersimpan. Memulihkan pengaturan yang tersimpan di penyunting ini. Bertanya dulu jika Anda sudah mengubah sesuatu.';

  @override
  String get segCancelTip => 'Batal. Menutup penyunting. Bertanya dulu jika Anda sudah mengubah sesuatu.';

  @override
  String get segSaveTip =>
      'Simpan segmen. Menyimpan pengaturan ini untuk semua kartu di segmen ini. Layar tidak berubah sekarang.';

  @override
  String get segSaveStartTip =>
      'Simpan & mulai hitung mundur. Menyimpan segmen dan langsung memulai hitung mundur di layar.';

  @override
  String get segSaveStopTip =>
      'Simpan & hentikan hitung mundur. Menyimpan segmen dan langsung menghentikan hitung mundur di layar.';

  @override
  String get segSaveUpdateTip =>
      'Simpan & perbarui hitung mundur. Menyimpan segmen dan langsung mengubah hitung mundur yang sedang berjalan di layar.';

  @override
  String get orderOpenTip => 'Urutan lagu. Menampilkan urutan bait, reff, dan pengulangan. Layar tidak berubah.';

  @override
  String get orderOnceTip =>
      'Ikuti lirik tanpa ulangan. Mengikuti urutan teks lirik tanpa pengulangan. Batalkan perubahan urutan mengembalikan susunan sebelumnya.';

  @override
  String get orderUseLibraryTip =>
      'Ikuti urutan pustaka. Kartu ini mengikuti urutan lagu di pustaka. Batalkan perubahan urutan mengembalikan susunan sebelumnya.';

  @override
  String orderPickTip(String order) {
    return '$order. Membuka pilihan urutan lagu. Tekan Esc untuk menutup daftar tanpa perubahan.';
  }

  @override
  String get orderUndoTip =>
      'Batalkan perubahan urutan. Mengembalikan urutan lagu seperti sebelum perubahan terakhir Anda. Langsung tersimpan.';

  @override
  String get orderAddMenuTip =>
      'Tambah bagian. Membuka daftar bagian yang bisa ditambahkan ke urutan. Belum ada yang ditambahkan sampai Anda memilih salah satu.';

  @override
  String get orderRepeatTip =>
      'Ulangi. Menaruh salinan lain bagian ini tepat setelahnya. Batalkan perubahan urutan menghapus salinan itu.';

  @override
  String get orderInsertNextTip =>
      'Tambahkan setelah bagian yang tayang. Menaruh salinan lain bagian ini tepat setelah bagian yang tayang. Batalkan perubahan urutan menghapus salinan itu.';

  @override
  String get orderAddTwoTip =>
      'Ulangi 2 kali lagi. Menaruh dua salinan lagi bagian ini tepat setelahnya. Batalkan perubahan urutan menghapus kedua salinan itu.';

  @override
  String get orderEarlierTip =>
      'Pindah ke atas. Memindahkan bagian ini satu tempat ke atas di urutan lagu. Batalkan perubahan urutan mengembalikannya.';

  @override
  String get orderLaterTip =>
      'Pindah ke bawah. Memindahkan bagian ini satu tempat ke bawah di urutan lagu. Batalkan perubahan urutan mengembalikannya.';

  @override
  String get orderTakeOutTip =>
      'Keluarkan dari urutan. Mengeluarkan bagian ini dari urutan, bukan dari lagu. Batalkan perubahan urutan mengembalikannya.';

  @override
  String get entranceResetTip =>
      'Atur ulang durasi dan gerak. Mengembalikan durasi dan gerak ke nilai bawaan. Ctrl+Z mengembalikan nilai Anda.';

  @override
  String get entrancePreviewTip => 'Pratinjau animasi. Memutar animasi di pratinjau kecil. Layar tidak berubah.';

  @override
  String overlayToggleTip(String name) {
    return '$name. Menampilkan atau menyembunyikannya hanya di pratinjau. Layar tidak berubah.';
  }

  @override
  String get sampleBackTip =>
      'Contoh sebelumnya. Menampilkan slide contoh sebelumnya di pratinjau. Layar tidak berubah.';

  @override
  String get sampleNextTip =>
      'Contoh berikutnya. Menampilkan slide contoh berikutnya di pratinjau. Layar tidak berubah.';

  @override
  String get editStageTip =>
      'Ubah tata letak Stage. Membuka tata letak Stage preset ini di editor. Perubahan Anda yang belum disimpan tetap ada.';

  @override
  String lyricPositionTip(String name) {
    return '$name. Memindahkan teks ke posisi ini di slide. Ctrl+Z memindahkannya kembali.';
  }

  @override
  String get replaceTip => 'Ganti. Mengganti gambar ini dengan file yang Anda pilih. Ctrl+Z mengembalikan gambar lama.';

  @override
  String get removePictureTip => 'Hapus. Menghapus gambar dari elemen ini. Ctrl+Z mengembalikannya.';

  @override
  String get layerBackTip =>
      'Geser lapisan ke belakang. Memindahkan lapisan terpilih satu langkah ke belakang. Ctrl+Z memajukannya lagi.';

  @override
  String get layerForwardTip =>
      'Geser lapisan ke depan. Memindahkan lapisan terpilih satu langkah ke depan. Ctrl+Z memundurkannya lagi.';

  @override
  String get removeLayerTip => 'Hapus. Menghapus lapisan terpilih dari gaya ini. Ctrl+Z mengembalikannya.';

  @override
  String get browseFileTip =>
      'Pilih file lokal. Menambahkan file pilihan Anda ke pustaka media dan memakainya. File aslinya tidak berubah.';

  @override
  String get openInEditorTip =>
      'Buka di editor. Memuat versi tersimpan ini ke editor sebagai draf. Tidak ada yang tersimpan sebelum Anda memilih Simpan preset.';

  @override
  String get closeCompareTip => 'Tutup perbandingan. Kembali ke editor. Tidak ada yang berubah.';

  @override
  String get layoutRefreshTip => 'Coba lagi. Memuat pratinjau sekali lagi. Layar tidak berubah.';

  @override
  String get backToEditorTip => 'Kembali ke editor. Menutup pratinjau besar. Tidak ada yang berubah.';

  @override
  String get prevSlideTip => 'Slide sebelumnya. Menampilkan slide sebelumnya di pratinjau. Layar tidak berubah.';

  @override
  String get nextSlideTip => 'Slide berikutnya. Menampilkan slide berikutnya di pratinjau. Layar tidak berubah.';

  @override
  String showElementTip(String name) {
    return 'Tampilkan $name. Menampilkan elemen ini lagi di layar ini. Ctrl+Z menyembunyikannya lagi.';
  }

  @override
  String hideElementTip(String name) {
    return 'Sembunyikan $name. Menyembunyikan elemen ini di layar ini. Ctrl+Z menampilkannya lagi.';
  }

  @override
  String get unlockTip =>
      'Buka kunci posisi dan ukuran. Anda bisa memindahkan dan mengubah ukuran elemen ini lagi. Ctrl+Z mengunci lagi.';

  @override
  String get lockTip =>
      'Kunci posisi dan ukuran. Elemen ini tidak bisa dipindah atau diubah ukurannya. Ctrl+Z membuka kuncinya.';

  @override
  String outputBackToTip(String screen) {
    return 'Kembali ke $screen. Menutup tampilan semua layar. Tidak ada yang berubah.';
  }

  @override
  String get overviewTip => 'Semua layar. Menampilkan semua layar bersama agar bisa dibandingkan. Layar tidak berubah.';

  @override
  String get compareScreensTip =>
      'Bandingkan layar. Menampilkan semua layar bersama agar bisa dibandingkan. Layar tidak berubah.';

  @override
  String get oneScreenTip => 'Tampilkan satu layar. Kembali menampilkan satu layar sekaligus. Layar tidak berubah.';

  @override
  String get enlargeTip => 'Perbesar pratinjau. Membuka pratinjau dalam tampilan besar. Tidak ada yang berubah.';

  @override
  String get slideBreaksTip =>
      'Batas slide. Menampilkan atau menyembunyikan pengaturan tempat ayat dibagi menjadi slide. Tidak ada yang berubah sebelum Anda menyimpan.';

  @override
  String get addElementTip =>
      'Tambah elemen. Membuka daftar elemen yang bisa ditambahkan. Tidak ada yang ditambahkan sebelum Anda memilih salah satu.';

  @override
  String addItemTip(String name) {
    return '$name. Menambahkan elemen ini ke tata letak. Ctrl+Z menghapusnya.';
  }

  @override
  String get elementDetailsTip => 'Lihat detail. Membuka pengaturan elemen ini. Tidak ada yang berubah.';

  @override
  String get copyTextStyleTip => 'Salin gaya teks. Mengingat font dan tampilan teks ini. Layar tidak berubah.';

  @override
  String get pasteTextStyleTip =>
      'Tempel gaya teks. Memberi teks ini font dan tampilan yang disalin. Ctrl+Z mengembalikan gaya lama.';

  @override
  String get duplicateElementTip =>
      'Duplikat elemen. Menambahkan salinan elemen ini di dekatnya. Ctrl+Z menghapus salinannya.';

  @override
  String get deleteElementTip => 'Hapus elemen. Menghapus elemen ini dari tata letak. Ctrl+Z mengembalikannya.';

  @override
  String get designsTitle => 'Elemen siap pakai';

  @override
  String get designsOpenTip =>
      'Elemen siap pakai. Membuka galeri desain untuk nama, judul, ayat, pengumuman, dan hitung mundur. Tidak ada yang ditambahkan sebelum Anda memilih salah satu.';

  @override
  String get designsHint =>
      'Pilih satu untuk menambahkannya. Nama dan judul diambil dari rundown yang tayang, ayat dari slide Alkitab. Warna, ukuran, dan font tiap bagian tetap bisa Anda ubah.';

  @override
  String get designsSpeaker => 'Nama pembicara';

  @override
  String get designsSermon => 'Judul khotbah';

  @override
  String get designsVerse => 'Ayat Alkitab';

  @override
  String get designsSong => 'Nyanyian';

  @override
  String get designsBroadcast => 'Siaran langsung';

  @override
  String get designsNotice => 'Pengumuman dan persembahan';

  @override
  String get designsBefore => 'Sebelum ibadah';

  @override
  String get designGlass => 'Kaca';

  @override
  String get designPorcelain => 'Porselen';

  @override
  String get designElegant => 'Elegan';

  @override
  String get designUnderline => 'Garis bawah';

  @override
  String get designFrame => 'Bingkai';

  @override
  String get designEditorial => 'Editorial';

  @override
  String get designCinema => 'Sinema';

  @override
  String get designTitleLower => 'Judul di bawah';

  @override
  String get designVerseLabel => 'Label ayat';

  @override
  String get designVerseCenter => 'Ayat di tengah';

  @override
  String get designVerseCard => 'Kartu bacaan';

  @override
  String get designQuote => 'Kutipan';

  @override
  String get designSongTag => 'Nyanyian jemaat';

  @override
  String get designSegmentTag => 'Penanda segmen';

  @override
  String get designLiveBadge => 'Lencana LANGSUNG';

  @override
  String get designTicker => 'Teks berjalan';

  @override
  String get designAnnouncement => 'Kartu pengumuman';

  @override
  String get designQris => 'QRIS persembahan';

  @override
  String get designCountdown => 'Hitung mundur';

  @override
  String get designWelcome => 'Selamat datang';

  @override
  String get designParts => 'Bagian';

  @override
  String designPartTip(String name) {
    return '$name. Memilih bagian ini untuk diubah. Tidak ada yang berubah di layar.';
  }

  @override
  String get designDelete => 'Hapus seluruh elemen';

  @override
  String get designDeleteTip =>
      'Hapus seluruh elemen. Menghapus semua bagian elemen siap pakai ini dari tata letak. Ctrl+Z mengembalikannya.';

  @override
  String get designFill => 'Isi dari rundown';

  @override
  String get designFillHint =>
      'Di layar, teks ini diisi dari kartu yang tayang. Teks di bawah hanya contoh untuk editor. Bila kartu tidak berisi nilai ini, teks ini tidak tampil.';

  @override
  String get designFieldTyped => 'Teks yang Anda ketik';

  @override
  String get designFieldSpeaker => 'Pembicara';

  @override
  String get designFieldTopic => 'Judul atau topik';

  @override
  String get designFieldSegment => 'Nama segmen';

  @override
  String get designFieldInitials => 'Inisial pembicara';

  @override
  String get designFieldTitle => 'Nama kartu';

  @override
  String get designFieldService => 'Nama ibadah';

  @override
  String get designFieldClock => 'Jam sekarang';

  @override
  String get designFieldCountdown => 'Hitung mundur segmen';

  @override
  String get designFieldLines => 'Baris yang Anda ketik, satu per satu';

  @override
  String get designFillServiceHint =>
      'Di layar, teks ini diisi nama ibadah yang tayang. Teks di bawah hanya contoh untuk editor.';

  @override
  String get designFillClockHint =>
      'Di layar, teks ini menunjukkan jam komputer booth. Teks di bawah hanya contoh untuk editor.';

  @override
  String get designFillCountdownHint =>
      'Di layar, teks ini menunjukkan sisa waktu hitung mundur segmen yang tayang. Atur hitung mundurnya di segmen. Tanpa hitung mundur, teks ini tidak tampil.';

  @override
  String get designFillLinesHint =>
      'Ketik satu baris untuk tiap pengumuman. Di layar, baris-baris ini tampil bergantian, masing-masing 8 detik.';

  @override
  String get hugFollow => 'Ikuti teks';

  @override
  String get hugTarget => 'Teks yang diikuti';

  @override
  String get hugAllText => 'Semua teks elemen ini';

  @override
  String get hugSide => 'Posisi terhadap teks';

  @override
  String get hugFill => 'Di belakang teks';

  @override
  String get hugLeft => 'Di kiri teks';

  @override
  String get hugRight => 'Di kanan teks';

  @override
  String get hugTop => 'Di atas teks';

  @override
  String get hugBottom => 'Di bawah teks';

  @override
  String get hugTopLeft => 'Sudut kiri atas';

  @override
  String get hugTopRight => 'Sudut kanan atas';

  @override
  String get hugHeight => 'Setinggi teks';

  @override
  String get hugSpace => 'Jarak dari teks';

  @override
  String copyStageToTip(String screen) {
    return 'Salin ke $screen. Mengganti tata letak Stage $screen dengan yang ini. Ctrl+Z mengembalikan tata letak lama.';
  }

  @override
  String copyStyleToTip(String screen) {
    return 'Salin ke $screen. Mengganti tata letak dan latar $screen dengan yang ini. Ctrl+Z mengembalikan yang lama.';
  }

  @override
  String get restoreSavedTip =>
      'Pulihkan tata letak tersimpan. Mengembalikan tata letak yang terakhir disimpan untuk layar ini. Ctrl+Z mengembalikan perubahan Anda.';

  @override
  String restoreScreenTip(String screen) {
    return 'Pulihkan tata letak tersimpan di $screen. Mengembalikan tata letak yang terakhir disimpan untuk $screen. Ctrl+Z mengembalikan perubahan Anda.';
  }

  @override
  String get previewExampleTip =>
      'Coba dengan gambar atau video. Memilih gambar atau video untuk dicoba di pratinjau. Tidak disimpan.';

  @override
  String get pictureFitTip =>
      'Tampilkan utuh. Memasukkan seluruh gambar ke dalam layar. Ctrl+Z mengembalikan ukuran lama.';

  @override
  String get pictureFillTip =>
      'Penuhi layar. Memenuhi seluruh layar dan memotong tepi gambar. Ctrl+Z mengembalikan ukuran lama.';

  @override
  String get resetFrameTip =>
      'Ikuti ukuran dari kartu. Menghapus ukuran dan posisi gambar buatan Anda di layar ini. Ctrl+Z mengembalikannya.';

  @override
  String get pictureSizeTip =>
      'Ukuran gambar. Membuka pengaturan ukuran dan posisi gambar. Tidak ada yang berubah sebelum Anda mengubahnya.';

  @override
  String textSettingsTip(String name) {
    return '$name. Membuka pengaturan font, ukuran, dan warna teks ini. Tidak ada yang berubah sebelum Anda mengubahnya.';
  }

  @override
  String get marginsResetTip =>
      'Kembalikan batas ke 5%. Mengatur keempat batas kembali ke 5%. Ctrl+Z mengembalikan nilai Anda.';

  @override
  String get boldTip => 'Tebal. Menyalakan atau mematikan huruf tebal untuk teks ini. Ctrl+Z mengurungkannya.';

  @override
  String get italicTip => 'Miring. Menyalakan atau mematikan huruf miring untuk teks ini. Ctrl+Z mengurungkannya.';

  @override
  String get capsTip =>
      'Huruf kapital. Menyalakan atau mematikan huruf kapital untuk teks ini. Ctrl+Z mengurungkannya.';

  @override
  String get fontForAllTip =>
      'Pakai font ini untuk semua teks di layar ini. Semua teks di layar ini memakai font ini. Ctrl+Z mengembalikan font lama.';

  @override
  String get originalBoxesTip =>
      'Pakai kotak teks asli. Menghapus kotak teks buatan Anda dan pengaturan lapisan di layar ini. Ctrl+Z mengembalikannya.';

  @override
  String get placeTip =>
      'Posisikan di layar. Membuka sembilan posisi untuk elemen ini. Tidak ada yang bergeser sebelum Anda memilih salah satu.';

  @override
  String get editCardLayoutTip =>
      'Atur tata letak kartu ini. Membuka editor tata letak untuk kartu ini. Tidak ada yang berubah sebelum Anda menyimpan.';

  @override
  String editPresetTip(String name) {
    return 'Edit preset “$name”. Membuka preset ini di editor tata letak. Tidak ada yang berubah sebelum Anda menyimpan di sana.';
  }

  @override
  String useAutoTip(String name) {
    return 'Pakai preset bawaan “$name”. Membatalkan preset yang Anda pilih untuk slide ini. Anda bisa memilihnya lagi nanti.';
  }

  @override
  String get sameChangeTip =>
      'Terapkan ke slide serupa. Memberi kotak teks yang sama di slide lain posisi dan gaya yang sama. Ctrl+Z mengembalikan yang lama.';

  @override
  String get addTextTip => 'Teks. Menambahkan kotak teks ke slide ini. Ctrl+Z menghapusnya.';

  @override
  String get addPictureTip => 'Gambar. Menambahkan file gambar pilihan Anda ke slide ini. Ctrl+Z menghapusnya.';

  @override
  String get stagePictureTip =>
      'Gambar. Menambahkan file gambar pilihan Anda ke tata letak Stage ini. Ctrl+Z menghapusnya.';

  @override
  String get addToStageTip =>
      'Tambah. Membuka daftar elemen untuk tata letak Stage ini. Tidak ada yang ditambahkan sebelum Anda memilih salah satu.';

  @override
  String get discardEditsTip =>
      'Buang perubahan. Membuang semua perubahan yang belum diterapkan. Ctrl+Z mengembalikannya.';

  @override
  String get applyTip =>
      'Terapkan. Menyimpan perubahan dan memperbarui layar yang memakainya. Urungkan mengembalikan pengaturan sebelumnya.';

  @override
  String get savePresetTip =>
      'Simpan preset. Menyimpan perubahan Anda pada preset ini. Layar yang sedang tayang dan memakainya langsung berubah.';

  @override
  String get lockAgainTip =>
      'Kunci lagi. Menonaktifkan pengeditan selama ibadah. Perubahan Anda yang belum disimpan tetap ada.';

  @override
  String get presetBackTip => 'Kembali ke preset. Kembali ke preset yang sedang Anda edit. Perubahan Anda tetap ada.';

  @override
  String get presetDefaultsTip =>
      'Preset awal per jenis konten. Menampilkan preset bawaan untuk tiap jenis konten. Perubahan di sana langsung tersimpan.';

  @override
  String get createCopyTip => 'Buat salinan. Menyimpan salinan preset ini dengan nama baru. Aslinya tidak berubah.';

  @override
  String get renamePresetTip => 'Ganti nama. Menyimpan nama baru untuk preset ini. Tata letaknya tidak berubah.';

  @override
  String backAskTip(String name) {
    return '$name. Kembali satu langkah. Aplikasi bertanya dulu jika ada perubahan yang belum disimpan.';
  }

  @override
  String saveFirstTip(String name) {
    return '$name. Simpan atau buang perubahan Anda dahulu. Tidak ada yang hilang.';
  }

  @override
  String get previousVersionsTip =>
      'Versi sebelumnya. Menampilkan versi lama preset ini yang tersimpan. Tidak ada yang berubah sebelum Anda membuka satu versi dan menyimpan.';

  @override
  String get discardPresetTip =>
      'Buang perubahan. Membuang semua perubahan preset ini yang belum disimpan. Tindakan ini tidak bisa diurungkan.';

  @override
  String get keepEditingTip =>
      'Lanjut mengedit. Menutup pertanyaan ini dan kembali ke editor. Perubahan Anda tetap ada.';

  @override
  String get discardLeaveTip =>
      'Buang perubahan. Membuang semua perubahan yang belum disimpan, lalu meninggalkan preset ini. Tindakan ini tidak bisa diurungkan.';

  @override
  String get loadLatestTip =>
      'Buang perubahan dan muat ulang. Membuang perubahan Anda yang belum disimpan dan memuat preset tersimpan terbaru. Tindakan ini tidak bisa diurungkan.';

  @override
  String get stageDefaultsTip =>
      'Tata letak Stage. Menampilkan atau menyembunyikan pilihan tata letak Stage untuk tiap jenis konten. Layar tidak berubah.';

  @override
  String get presetDetailsTip =>
      'Lapisan dan gaya. Menampilkan atau menyembunyikan pengaturan lapisan dan gaya preset ini. Layar tidak berubah.';

  @override
  String get screenAudienceTip =>
      'Layar jemaat. Menampilkan tata letak layar jemaat di editor. Tayangan tidak berubah.';

  @override
  String get screenBroadcastTip => 'Broadcast. Menampilkan layar Broadcast di editor. Layar tidak berubah.';

  @override
  String get screenStageTip => 'Stage. Menampilkan layar Stage di editor. Layar tidak berubah.';

  @override
  String get usePresetStyleTip =>
      'Pakai gaya teks preset. Memberi layar ini gaya teks dan pita gelap dari preset. Ctrl+Z mengembalikan gaya lama.';

  @override
  String get renameDraftTip =>
      'Ganti nama. Anda bisa mengetik nama baru. Nama baru berlaku setelah Anda memilih Terapkan.';

  @override
  String get addPresetTip => 'Tambah preset. Meminta nama, lalu menyimpan salinan preset ini. Aslinya tidak berubah.';

  @override
  String get loadPresetsTip =>
      'Muat ulang preset tampilan. Memuat daftar preset dari booth sekali lagi. Tidak ada yang lain berubah.';

  @override
  String get addOutputTip =>
      'Tambah output. Menambahkan output ke daftar. Layar tidak berubah sebelum Anda memilih Terapkan.';

  @override
  String get addNdiTip =>
      'Tambah output NDI. Menambahkan output NDI ke daftar. Layar tidak berubah sebelum Anda memilih Terapkan.';

  @override
  String get addDisplayTip =>
      'Tambah output layar. Menambahkan output untuk monitor ke daftar. Layar tidak berubah sebelum Anda memilih Terapkan.';

  @override
  String get removeOutputTip =>
      'Hapus. Menghapus output ini dari daftar saat Anda memilih Terapkan. Ctrl+Z mengembalikannya.';

  @override
  String get removeOutputBtnTip =>
      'Hapus output. Menghapus output ini dari daftar saat Anda memilih Terapkan. Ctrl+Z mengembalikannya.';

  @override
  String get advancedOutputTip => 'Pengaturan lanjutan. Menampilkan lebar dan tinggi output ini. Layar tidak berubah.';

  @override
  String get advancedAlphaTip =>
      'Pengaturan lanjutan. Menampilkan pengaturan transparansi output ini. Layar tidak berubah.';

  @override
  String get scrFrameRateTip =>
      'Frame rate semua output. Pilih frame rate yang sama dengan mixer video. Layar berubah saat Anda memilih Terapkan.';

  @override
  String archivedTip(String name) {
    return '$name. Menampilkan atau menyembunyikan preset yang diarsipkan. Tidak ada yang berubah.';
  }

  @override
  String get confirmKeepTip => 'Menutup pertanyaan ini. Tidak ada yang berubah.';

  @override
  String get renameSaveTip => 'Simpan nama. Menyimpan nama baru di booth. Anda dapat mengganti namanya lagi nanti.';

  @override
  String get renameKeepTip =>
      'Pakai nama tersimpan. Menutup editor dan membuang draf Anda. Nama yang tersimpan tidak berubah.';

  @override
  String get renameReplaceTip =>
      'Ganti dengan draf. Menyimpan draf Anda sebagai nama. Nama yang tersimpan sekarang diganti.';

  @override
  String get renameRetryTip =>
      'Coba simpan lagi. Mengirim draf Anda ke booth sekali lagi. Draf tetap ada sampai tersimpan.';

  @override
  String renameSourceTip(String name) {
    return 'Pakai judul asli. Memasukkan “$name” ke kotak. Judul belum tersimpan sebelum Anda memilih Simpan nama.';
  }

  @override
  String get readingApplyTip => 'Terapkan. Menyimpan naskah ini pada kartu. Anda dapat mengubahnya lagi.';

  @override
  String get readingManuscriptTip =>
      'Naskah PIC. Membuka kotak untuk menulis bacaan kartu ini. Tidak ada yang tersimpan sebelum Anda memilih Terapkan.';

  @override
  String get readingEditTip =>
      'Naskah PIC. Membuka naskah agar dapat Anda ubah. Tidak ada yang tersimpan sebelum Anda memilih Terapkan.';

  @override
  String get readingCopyTip => 'Salin teks. Menyalin naskah ke papan klip. Kartu dan layar tidak berubah.';

  @override
  String get readingPrepareTip =>
      'Siapkan slide. Membuka langkah tambah teks dengan naskah ini. Kartu tidak berubah sampai Anda menambahkan slide.';

  @override
  String frBackTip(String step) {
    return 'Kembali: $step. Kembali satu langkah. Pilihan Anda tetap ada.';
  }

  @override
  String frNextTip(String step) {
    return 'Lanjut: $step. Pindah ke langkah berikutnya. Belum ada yang tersimpan.';
  }

  @override
  String get frSaveTip =>
      'Simpan pengaturan. Menyimpan pilihan Anda di komputer ini dan lanjut ke langkah terakhir. Anda dapat mengubahnya nanti di Pengaturan.';

  @override
  String get frSaveImportTip =>
      'Simpan dan impor. Menyimpan pengaturan Anda, lalu mengimpor pustaka. File asli Anda tidak berubah.';

  @override
  String get frRetrySaveTip =>
      'Coba simpan lagi. Mencoba menyimpan pengaturan Anda sekali lagi. Pilihan Anda tetap ada.';

  @override
  String get frStartTip =>
      'Mulai myPresenter. Menutup panduan ini dan membuka aplikasi. Pengaturan Anda sudah tersimpan.';

  @override
  String get frIdentifyTip =>
      'Identifikasi layar. Menampilkan nomor tiap layar selama 3 detik. Nomor menutupi gambar di layar itu.';

  @override
  String frOperatorHereTip(int n) {
    return 'Gunakan layar $n untuk operator. Menjadikan layar $n sebagai layar operator. Pilihan ini tersimpan saat Anda menyimpan pengaturan.';
  }

  @override
  String frRemoveOutputTip(String name) {
    return 'Hapus $name. Mengeluarkan output NDI ini dari daftar. Anda dapat menambahkannya lagi dengan Tambah output NDI.';
  }

  @override
  String get frAddNdiTip =>
      'Tambah output NDI. Menambahkan satu output NDI ke daftar. Output ini tersimpan saat Anda menyimpan pengaturan.';

  @override
  String get setTestToneTip =>
      'Putar suara uji. Memutar nada pendek di perangkat audio yang Anda pilih. Orang di ruangan dapat mendengarnya.';

  @override
  String get setShowTokenTip =>
      'Tampilkan. Menampilkan token di layar ini. Siapa pun yang melihat layar dapat membacanya.';

  @override
  String get setHideTokenTip => 'Sembunyikan. Menyembunyikan token. Token tidak berubah.';

  @override
  String get setCopyTip => 'Salin. Menyalin token ke papan klip. Bagikan hanya kepada orang yang Anda percaya.';

  @override
  String get setCopiedTip =>
      'Token disalin. Menyalin token ke papan klip sekali lagi. Bagikan hanya kepada orang yang Anda percaya.';

  @override
  String get healthRecheckTip =>
      'Periksa ulang sistem. Memeriksa booth sekali lagi dan memperbarui daftar ini. Layar tidak berubah.';

  @override
  String healthSafeFixesTip(int n) {
    return 'Terapkan perbaikan aman ($n). Menerapkan semua perbaikan aman di daftar ini. Tayangan dan siaran tidak berubah.';
  }

  @override
  String get healthFixTip =>
      'Terapkan perbaikan. Menerapkan perbaikan yang dijelaskan di sini. Tombol Urungkan muncul jika perbaikan dapat dibatalkan.';

  @override
  String get healthUndoTip => 'Urungkan. Mengembalikan pengaturan yang diubah perbaikan ini.';

  @override
  String get healthShowStepsTip =>
      'Lihat langkah. Menampilkan langkah yang Anda lakukan sendiri untuk memperbaiki ini. Tidak ada yang berubah.';

  @override
  String get healthHideStepsTip => 'Tutup langkah. Menyembunyikan langkah. Tidak ada yang berubah.';

  @override
  String get signalPathTip =>
      'Jalur siaran. Menampilkan atau menyembunyikan hasil bacaan NDI untuk sumber ini. Tidak ada yang berubah.';

  @override
  String get signalTestTip =>
      'Uji NDI di Preview. Dua bingkai bernomor menggantikan gambar di input selama maksimal dua detik. Biarkan input di Preview OBS, jangan di Program.';

  @override
  String get signalTestingTip => 'Memeriksa kedua bingkai… Bingkai uji sedang tampil di input. Tunggu hasilnya.';

  @override
  String get signalCaptureTip =>
      'Lihat Program OBS. Mengambil satu gambar dari output Program OBS dan menampilkannya di bawah. Layar tidak berubah.';

  @override
  String get helpPracticeTip =>
      'Latihan 5 menit. Membuka simulasi ibadah dengan slide contoh. Tidak ada yang tampil di ruangan atau siaran.';

  @override
  String get helpAskTip =>
      'Tanya. Mengirim pertanyaan Anda ke asisten. Asisten hanya mengusulkan perubahan. Tidak ada yang berubah sebelum Anda memilih Jalankan.';

  @override
  String get helpNewTip =>
      'Percakapan baru. Mengosongkan percakapan ini. Usulan yang masih terbuka dibatalkan dan tidak dijalankan.';

  @override
  String get helpKeepCardTip => 'Batal. Kartu tetap ada di rundown. Tidak ada yang berubah.';

  @override
  String get helpRunConfirmTip => 'Jalankan. Meminta konfirmasi dulu. Usulan ini mengeluarkan kartu dari rundown.';

  @override
  String get helpRemoveCardTip =>
      'Keluarkan kartu. Menjalankan usulan dan mengeluarkan kartu dari rundown. Pilih Batal untuk mempertahankannya.';

  @override
  String get helpCancelTip => 'Batal. Membuang usulan ini tanpa menjalankannya. Tidak ada yang berubah.';

  @override
  String helpPageTip(String title) {
    return '$title. Membuka halaman panduan ini. Tidak ada yang berubah.';
  }

  @override
  String get helpOtherTip =>
      'Masalah lain. Kembali ke daftar masalah. Perbaikan yang masih terbuka dibatalkan dan tidak dijalankan.';

  @override
  String get helpAskAssistantTip =>
      'Tanya asisten. Mengirim masalah ini ke asisten. Asisten hanya mengusulkan perbaikan. Anda yang memutuskan untuk menjalankannya.';

  @override
  String get canvaEarlierTip =>
      'Halaman sebelumnya. Menampilkan halaman sebelumnya dari desain Canva ini. Belum ada yang diimpor.';

  @override
  String get canvaLaterTip =>
      'Halaman berikutnya. Menampilkan halaman berikutnya dari desain Canva ini. Belum ada yang diimpor.';

  @override
  String get checkReplaceBackgroundTip =>
      'Ganti latar. Membuka pustaka untuk memilih latar baru. Semua kartu yang memakai file hilang ini ikut berganti.';

  @override
  String get checkReplaceFileTip =>
      'Ganti file. Membuka pustaka untuk memilih file lain. Semua kartu yang memakai file hilang ini ikut berganti.';

  @override
  String get checkFindFileTip =>
      'Temukan file… Membuka pemilih file. Semua kartu yang memakai file hilang ini memakai file yang Anda pilih.';

  @override
  String get mediaChangeLinkTip => 'Ganti tautan. Kembali ke kotak tautan. Tidak ada yang diimpor.';

  @override
  String get canvaCheckCloseTip => 'Tutup. Menutup jendela ini dan menghentikan pemeriksaan. Tidak ada yang diimpor.';

  @override
  String get driveBackgroundTip =>
      'Lanjutkan di latar belakang. Menutup jendela ini selagi impor berjalan. Temukan file di pustaka setelah selesai.';

  @override
  String get canvaPagesCheckTip =>
      'Periksa halaman. Membaca tautan Canva dan menampilkan halamannya. Belum ada yang diimpor.';

  @override
  String get driveImportGoTip =>
      'Impor. Mengambil file dari Google Drive dan menaruhnya di pustaka. File Anda di Google Drive tidak berubah.';

  @override
  String get canvaImportVideoTip =>
      'Impor video. Mengambil halaman ini sebagai video dan menaruhnya di pustaka. Desain Canva Anda tidak berubah.';

  @override
  String get canvaImportPosterTip =>
      'Impor poster. Mengambil halaman ini sebagai gambar dan menaruhnya di pustaka. Desain Canva Anda tidak berubah.';

  @override
  String get canvaBackgroundTip =>
      'Lanjutkan di latar belakang. Menutup panel ini selagi Canva menyiapkan slide. Pilih Canva lagi untuk melihat kemajuannya.';

  @override
  String get importDoneTip => 'Selesai. Menutup panel ini. Slide yang diimpor tetap ada di pustaka.';

  @override
  String get importChooseTip =>
      'Pilih… Membuka pemilih file untuk file PDF atau PowerPoint. Tidak ada yang diimpor sebelum Anda memilih Impor.';

  @override
  String get importDriveTip =>
      'Google Drive. Beralih ke kotak tautan untuk file di Google Drive. Belum ada yang diimpor.';

  @override
  String get importCanvaTip => 'Canva. Beralih ke kotak tautan untuk desain Canva. Belum ada yang diimpor.';

  @override
  String importLibraryTip(String name) {
    return '$name. Menyimpan file yang diimpor di pustaka $name. Belum ada yang diimpor.';
  }

  @override
  String get importPrepareTip =>
      'Siapkan slide. Membaca tautan Canva dan membuat slide di pustaka. Desain Canva Anda tidak berubah.';

  @override
  String get importGoTip => 'Impor. Mengubah file menjadi slide dan menyimpannya di pustaka. File asli tidak berubah.';

  @override
  String get planImportTip =>
      'Impor presentasi… Membuka panel impor untuk file PDF, file PowerPoint, atau tautan. Tidak ada yang diimpor sebelum Anda memulainya.';

  @override
  String get planAllTip => 'Semua. Menampilkan presentasi dari semua pustaka. Tidak ada yang berubah.';

  @override
  String planLibraryTip(String name) {
    return '$name. Hanya menampilkan presentasi dari pustaka ini. Tidak ada yang berubah.';
  }

  @override
  String planLibraryMenuTip(String name) {
    return '$name. Membuka daftar pustaka. Pilih satu untuk menyaring hasil.';
  }

  @override
  String get planAddHitTip =>
      'Tambah. Menambahkan item ini ke rundown setelah kartu yang dipilih. Layar tidak berubah.';

  @override
  String get planAddSectionTip =>
      'Tambah segmen. Membuka baris untuk mengetik nama segmen. Tidak ada yang ditambahkan sebelum Anda menekan Enter.';

  @override
  String get planAddNoteTip =>
      'Tambah catatan Stage. Membuka baris untuk mengetik catatan bagi layar Stage. Tidak ada yang ditambahkan sebelum Anda menekan Enter.';

  @override
  String get planCheckTip =>
      'Kesiapan. Memeriksa rundown ini untuk mencari file yang hilang dan masalah slide. Isi rundown tidak berubah.';

  @override
  String get planEveryGroupTip =>
      'Ikuti lirik tanpa ulangan. Memutar setiap bagian lagu satu kali pada kartu ini. Kartu lain tidak berubah.';

  @override
  String planArrangementDefaultTip(String name) {
    return '$name (bawaan lagu). Mengikuti urutan lagu di pustaka. Kartu lain tidak berubah.';
  }

  @override
  String planArrangementTip(String name) {
    return '$name. Memakai urutan ini hanya pada kartu ini. Lagu di pustaka tetap sama.';
  }

  @override
  String get moveShowTip =>
      'Tampilkan. Menampilkan kode pemulihan di layar ini. Siapa pun yang melihat layar dapat membacanya.';

  @override
  String get moveHideTip => 'Sembunyikan. Menyembunyikan kode pemulihan. Kode tidak berubah.';

  @override
  String get moveCopyTip => 'Salin. Menyalin kode ke papan klip. Bagikan hanya kepada orang yang Anda percaya.';

  @override
  String get moveCopiedTip =>
      'Disalin. Menyalin kode ke papan klip sekali lagi. Bagikan hanya kepada orang yang Anda percaya.';

  @override
  String get movePauseTip =>
      'Jeda. Menjeda pencadangan cloud di komputer ini. Pilih Lanjutkan sinkronisasi untuk memulainya lagi.';

  @override
  String get moveResumeTip =>
      'Lanjutkan sinkronisasi. Memulai lagi pencadangan cloud di komputer ini. Tidak ada yang dihapus.';

  @override
  String get moveLoginTip =>
      'Periksa item masuk. Membuka pengaturan Item Masuk di macOS. Izinkan myPresenter di sana agar sinkronisasi dapat berjalan.';

  @override
  String get moveSyncTip =>
      'Sinkronkan sekarang. Menyalin teks, pengaturan, dan media dari ibadah yang dipilih ke cadangan cloud. File di komputer ini tidak berubah.';

  @override
  String get moveCancelTip =>
      'Batal. Menghentikan transfer yang sedang berjalan. Tidak ada yang dihapus dari komputer lama.';

  @override
  String get moveBrowseTip => 'Telusuri. Membuka pemilih folder. Belum ada yang disalin.';

  @override
  String get moveBackTip => 'Kembali. Kembali ke daftar metode. Tidak ada yang disalin.';

  @override
  String get moveAcceptTip =>
      'Pulihkan di komputer ini. Menyalin booth dari komputer lama ke komputer ini. Komputer lama tetap menyimpan file-nya.';

  @override
  String get moveBeginTip =>
      'Mulai transfer. Menyalin booth ini ke komputer baru dengan metode yang Anda pilih. File Anda di sini tidak berubah.';

  @override
  String get moveRoutineTip =>
      'Cadangan rutin cloud. Beralih ke pemulihan dari cadangan rutin cloud. Belum ada yang dipulihkan.';

  @override
  String get moveTextTip =>
      'Pulihkan teks dan pengaturan saja. Beralih ke pemulihan lirik, liturgi, rundown, dan pengaturan saja. Belum ada yang dipulihkan.';

  @override
  String get moveLanguageTip => 'Bahasa dan pustaka. Kembali ke langkah pertama penyiapan. Belum ada yang dipulihkan.';

  @override
  String get moveRestartTip =>
      'Mulai ulang myPresenter. Menutup myPresenter sekarang. Buka lagi untuk memeriksa layar, NDI, dan audio.';

  @override
  String get boothDisconnectTip =>
      'Putuskan. Bertanya dulu, lalu mengakhiri akses perangkat ini ke booth ini. Layar tidak berubah.';

  @override
  String get boothCopyIdTip => 'Salin. Menyalin ID akses ke papan klip. Hal lain tidak berubah.';

  @override
  String get boothCopiedIdTip => 'ID disalin. Menyalin ID akses ke papan klip sekali lagi. Hal lain tidak berubah.';

  @override
  String get boothShowPasscodeTip =>
      'Tampilkan. Menampilkan kode akses di layar ini. Siapa pun yang melihat layar dapat membacanya.';

  @override
  String get boothHidePasscodeTip => 'Sembunyikan. Menyembunyikan kode akses. Kode akses tidak berubah.';

  @override
  String get boothMoreHistoryTip =>
      'Lihat semua sesi. Menampilkan semua sesi jarak jauh di riwayat. Tidak ada yang berubah.';

  @override
  String get boothLessHistoryTip => 'Lihat sesi terbaru. Hanya menampilkan enam sesi terbaru. Tidak ada yang berubah.';

  @override
  String get siteCopyTip => 'Salin tautan. Menyalin alamat situs ke papan klip. Hal lain tidak berubah.';

  @override
  String get siteCopiedTip =>
      'Tautan disalin. Menyalin alamat situs ke papan klip sekali lagi. Hal lain tidak berubah.';

  @override
  String get lockUnlockTip =>
      'Memungkinkan Anda mengedit saat ibadah berlangsung. Pilih Kunci lagi untuk berhenti mengedit.';

  @override
  String get setDiscardTip =>
      'Buang perubahan. Membuang perubahan yang menunggu Terapkan. Anda tidak dapat memulihkannya.';

  @override
  String get setApplyTip =>
      'Terapkan. Menyimpan perubahan yang menunggu dan menerapkannya ke booth sekarang. Audio dan koneksi dapat berubah saat ibadah berlangsung.';

  @override
  String get setImportTip =>
      'Impor dari ProPresenter. Bertanya dulu, lalu mengganti pustaka saat ini. Booth menyimpan cadangan lebih dulu dan slide yang tayang tetap tayang.';

  @override
  String get setBackupSettingsTip =>
      'Pengaturan cadangan. Menampilkan atau menyembunyikan folder cadangan dan jumlah cadangan yang disimpan. Tidak ada yang berubah.';

  @override
  String get setRestoreTip =>
      'Pulihkan pustaka. Bertanya dulu, lalu mengganti pustaka saat ini dengan cadangan ini. Booth menyimpan cadangan pustaka saat ini lebih dulu.';

  @override
  String get setAllBackupsTip =>
      'Lihat semua cadangan. Menampilkan semua cadangan yang tersimpan. Tidak ada yang berubah.';

  @override
  String get setFewerBackupsTip =>
      'Lihat empat terbaru. Hanya menampilkan empat cadangan terbaru. Tidak ada yang berubah.';

  @override
  String get standbyChooseTip =>
      'Pilih gambar. Membuka pemilih file. Gambar yang Anda pilih menjadi logo di layar. Pilihan ini langsung tersimpan.';

  @override
  String get standbyReplaceTip =>
      'Ganti… Membuka pemilih file. Gambar yang Anda pilih menggantikan logo di layar. Pilihan ini langsung tersimpan.';

  @override
  String get standbyUseBlackTip =>
      'Pakai hitam. Melepas gambar logo dan memakai layar hitam. File gambar tetap ada di pustaka.';

  @override
  String get setResetShortcutsTip =>
      'Kembalikan ke awal. Menyalakan lagi pintasan mode dan tombol huruf. Pengaturan lain tidak berubah.';

  @override
  String get setResetAppearanceTip =>
      'Kembalikan ke awal. Mengatur ukuran teks minimum ke Sistem dan mematikan opsi kontras dan gerakan. Hanya jendela operator yang berubah.';

  @override
  String get setNewTokenTip =>
      'Ganti token. Bertanya dulu, lalu membuat token API baru. Aplikasi yang memakai token lama akan terputus.';

  @override
  String get restartToUpdateTip =>
      'Mulai ulang untuk memperbarui. Menutup myPresenter dan membukanya lagi dengan versi baru. Saat ibadah berlangsung, aplikasi bertanya dulu.';

  @override
  String get setCheckUpdatesTip =>
      'Periksa pembaruan. Menanyakan ke server pembaruan apakah ada versi baru. Versi baru baru dipasang saat Anda memulai ulang.';

  @override
  String get discardPresetEditsTip =>
      'Buang perubahan. Membuang semua perubahan pada preset ini yang belum diterapkan. Anda tidak dapat mengurungkan langkah ini.';

  @override
  String get fontsOurs => 'Pilihan myPresenter';

  @override
  String get fontsSystem => 'Di komputer ini';

  @override
  String get fontsUsed => 'Dipakai di pustaka Anda';

  @override
  String get fontsLyrics => 'Lirik';

  @override
  String get fontsTitles => 'Judul';

  @override
  String get fontsVerses => 'Ayat dan kutipan';

  @override
  String get fontsMissing => 'Tidak ada di komputer ini';

  @override
  String get fontsUsedMissing => 'Dipakai, tidak ada di komputer ini';

  @override
  String get fontsSample => 'Kasih karunia dan damai sejahtera';

  @override
  String fontsTab(String name, int count) {
    return '$name ($count)';
  }

  @override
  String get fontPickerTip =>
      'Font. Membuka daftar font dengan contoh teks ini. Teks baru berubah saat Anda memilih font.';

  @override
  String get fontsOursTip =>
      'Pilihan myPresenter. Menampilkan font yang dipakai di pustaka Anda, lalu font bawaan myPresenter. Font bawaan myPresenter tampil sama di semua booth.';

  @override
  String get fontsSystemTip =>
      'Di komputer ini. Menampilkan font yang terpasang di komputer booth. Booth lain bisa menampilkan font yang berbeda.';

  @override
  String get bgLibrary => 'Latar';

  @override
  String get bgOpenTip =>
      'Latar. Membuka semua latar dengan pratinjau bergerak. Tidak ada yang berubah sampai Anda memilih.';

  @override
  String get bgFind => 'Cari latar: salib, salju, biru';

  @override
  String get bgFindShort => 'Cari';

  @override
  String get bgCategory => 'Kategori';

  @override
  String get bgAll => 'Semua latar';

  @override
  String get bgAllShort => 'Semua';

  @override
  String get bgChurch => 'Buatan gereja';

  @override
  String get bgChurchYear => 'Kalender gereja';

  @override
  String get bgThemes => 'Tema dan pola';

  @override
  String get bgNow => 'sekarang';

  @override
  String get bgTomorrow => 'besok';

  @override
  String bgInDays(int days) {
    return '$days hari lagi';
  }

  @override
  String get bgClose => 'Tutup';

  @override
  String get bgCloseTip => 'Tutup. Menutup jendela ini. Tidak ada yang berubah.';

  @override
  String get bgMake => 'Buat latar';

  @override
  String get bgMakeTip => 'Buat latar. Membuka pembuat latar. Layar tidak berubah.';

  @override
  String get bgEdit => 'Ubah';

  @override
  String get bgEditTip =>
      'Ubah. Membuka latar ini di pembuat latar. Lagu yang memakainya ikut berubah saat Anda menyimpan.';

  @override
  String get bgMakeFrom => 'Buat latar baru dari ini';

  @override
  String get bgMakeFromTip => 'Buat latar baru dari ini. Membuka salinannya di pembuat latar. Latar ini tidak berubah.';

  @override
  String get bgDelete => 'Hapus';

  @override
  String get bgDeleteTip => 'Hapus. Menghapus latar ini dari pustaka. Ctrl+Z mengembalikannya.';

  @override
  String bgDeleted(String name) {
    return 'Dihapus: $name';
  }

  @override
  String get bgPickHint => 'Klik latar untuk memakainya. Arahkan penunjuk ke latar untuk melihat gerakannya.';

  @override
  String get bgLibraryHint => 'Untuk memakai latar ini, buka kartu lagu di rundown, lalu pilih Latar.';

  @override
  String get bgVerse => 'Bait';

  @override
  String get bgChorus => 'Reff';

  @override
  String get bgBridge => 'Bridge';

  @override
  String get bgPartTip => 'Bagian lagu. Menunjukkan rupa latar pada bagian ini. Hanya pratinjau ini yang berubah.';

  @override
  String get bgPlay => 'Putar';

  @override
  String get bgPlayTip => 'Putar. Menjalankan gerakan di pratinjau ini. Layar tidak berubah.';

  @override
  String get bgPause => 'Jeda';

  @override
  String get bgPauseTip => 'Jeda. Menghentikan gerakan di pratinjau ini. Layar tidak berubah.';

  @override
  String get bgWordsVerse => 'Bagi Tuhan kemuliaan,\nbesar karya-Nya';

  @override
  String get bgWordsChorus => 'Puji Tuhan, puji Tuhan,\nbiar bumi mendengar';

  @override
  String get bgWordsBridge => 'Datanglah pada Bapa\nlewat Yesus Sang Putra';

  @override
  String get bgName => 'Nama latar ini';

  @override
  String get bgUntitled => 'Latar baru';

  @override
  String get bgStateNew => 'Belum disimpan';

  @override
  String get bgStateChanged => 'Perubahan belum disimpan';

  @override
  String get bgStateSaved => 'Tersimpan';

  @override
  String get bgLeaveTip =>
      'Kembali ke Latar. Menutup pembuat latar. Anda ditanya dulu jika ada perubahan yang belum disimpan.';

  @override
  String get bgLeaveTitle => 'Tutup tanpa menyimpan?';

  @override
  String get bgLeaveBody => 'Perubahan pada latar ini akan hilang.';

  @override
  String get bgLeaveKeep => 'Lanjut mengedit';

  @override
  String get bgLeaveAct => 'Buang perubahan';

  @override
  String get bgUndo => 'Urungkan';

  @override
  String get bgUndoTip =>
      'Urungkan (Ctrl+Z). Mundur satu perubahan pada latar ini. Ctrl+Y mengembalikan perubahan itu.';

  @override
  String get bgRedo => 'Ulangi';

  @override
  String get bgRedoTip => 'Ulangi (Ctrl+Y). Mengembalikan perubahan yang baru Anda urungkan.';

  @override
  String get bgVary => 'Variasi';

  @override
  String get bgVaryTip =>
      'Variasi. Menampilkan 18 versi lain dari latar ini. Tidak ada yang berubah sampai Anda memilih.';

  @override
  String get bgSave => 'Simpan';

  @override
  String get bgSaveTip => 'Simpan (Ctrl+S). Menyimpan latar ini di pustaka Anda. Lagu yang memakainya ikut berubah.';

  @override
  String get bgSaveUse => 'Simpan dan pakai';

  @override
  String get bgSaveUseTip =>
      'Simpan dan pakai. Menyimpan latar ini di pustaka Anda dan memakainya di sini. Pembuat latar lalu tertutup.';

  @override
  String bgSaved(String name) {
    return '“$name” disimpan';
  }

  @override
  String get bgNoPreview =>
      'Pratinjau bergerak hanya tersedia di komputer booth. Perubahan dan Simpan tetap berfungsi di sini.';

  @override
  String bgPeek(String name) {
    return 'Pratinjau: $name';
  }

  @override
  String get bgWords => 'Contoh lirik';

  @override
  String get bgWordsTip =>
      'Contoh lirik. Menampilkan atau menyembunyikan contoh lirik di pratinjau ini. Latar tidak berubah.';

  @override
  String get bgFull => 'Layar penuh';

  @override
  String get bgFullTip => 'Layar penuh. Hanya menampilkan pratinjau. Esc kembali ke pengaturan.';

  @override
  String get bgFullOff => 'Tutup layar penuh';

  @override
  String get bgFullOffTip => 'Tutup layar penuh (Esc). Kembali ke pengaturan. Tidak ada yang berubah.';

  @override
  String get bgLayers => 'Lapisan';

  @override
  String get bgFilters => 'Filter';

  @override
  String get bgColours => 'Warna';

  @override
  String get bgOwnColours => 'Warna sendiri';

  @override
  String get bgColoursTip => 'Warna. Membuka warna latar ini. Tidak ada yang berubah sampai Anda mengubah pengaturan.';

  @override
  String get bgWhole => 'Seluruh latar';

  @override
  String get bgWholeName => 'Cahaya dan gerak';

  @override
  String get bgWholeTip =>
      'Cahaya, gerak. Membuka pengaturan untuk seluruh latar. Tidak ada yang berubah sampai Anda mengubah pengaturan.';

  @override
  String bgNodeTip(String name) {
    return '$name. Membuka pengaturan bagian ini. Seret untuk mengubah urutannya.';
  }

  @override
  String bgWorkTip(String name) {
    return '$name. Membuka pengaturan gambar ini. Lapisan dan filter berada di atasnya.';
  }

  @override
  String get bgAddLayer => 'Tambah lapisan';

  @override
  String get bgAddLayerTip =>
      'Tambah lapisan. Menampilkan pola dan objek yang bisa ditambahkan. Tidak ada yang berubah sampai Anda memilih.';

  @override
  String get bgAddFilter => 'Tambah filter';

  @override
  String get bgAddFilterTip =>
      'Tambah filter. Menampilkan filter untuk seluruh gambar. Tidak ada yang berubah sampai Anda memilih.';

  @override
  String bgMostTip(int most) {
    return 'Tambah. Latar ini sudah berisi $most, jumlah terbanyak. Hapus satu dulu.';
  }

  @override
  String get bgSwapLayer => 'Ganti lapisan ini';

  @override
  String get bgSwapFilter => 'Ganti filter ini';

  @override
  String get bgSwap => 'Ganti';

  @override
  String get bgSwapLayerTip => 'Ganti. Menampilkan pola dan objek lain untuk lapisan ini. Letak dan warnanya tetap.';

  @override
  String get bgSwapFilterTip =>
      'Ganti. Menampilkan filter lain untuk posisi ini. Tidak ada yang berubah sampai Anda memilih.';

  @override
  String get bgStartFrom => 'Mulai dari';

  @override
  String get bgObjects => 'Objek';

  @override
  String get bgThreePictures => 'Latar ini sudah berisi tiga objek atau gambar. Hapus satu untuk menambah yang lain.';

  @override
  String get bgShelfClose => 'Tutup';

  @override
  String get bgShelfCloseTip => 'Tutup (Esc). Menampilkan lagi latar siap pakai. Hasil kerja Anda tetap ada.';

  @override
  String get bgApart => 'Perbedaan';

  @override
  String get bgApartTip => 'Perbedaan. Nilai kecil tetap mirip latar ini. Nilai besar makin berbeda.';

  @override
  String get bgAgain => 'Acak lagi';

  @override
  String get bgAgainTip => 'Acak lagi. Membuat 18 versi baru. Latar Anda tidak berubah.';

  @override
  String bgVariation(int n) {
    return 'Versi $n';
  }

  @override
  String bgLayerOf(int n, int total) {
    return 'Lapisan $n dari $total';
  }

  @override
  String bgFilterOf(int n, int total) {
    return 'Filter $n dari $total';
  }

  @override
  String get bgHide => 'Sembunyikan';

  @override
  String get bgHideTip => 'Sembunyikan. Latar tidak menampilkan bagian ini. Klik lagi untuk menampilkannya.';

  @override
  String get bgShow => 'Tampilkan';

  @override
  String get bgUnhideTip => 'Tampilkan. Latar menampilkan bagian ini lagi.';

  @override
  String get bgEarlier => 'Geser ke kiri';

  @override
  String get bgEarlierTip => 'Geser ke kiri. Meletakkan lapisan ini di belakang lapisan di kirinya.';

  @override
  String get bgEarlierFilterTip => 'Geser ke kiri. Filter ini bekerja sebelum filter di kirinya.';

  @override
  String get bgLater => 'Geser ke kanan';

  @override
  String get bgLaterTip => 'Geser ke kanan. Meletakkan lapisan ini di depan lapisan di kanannya.';

  @override
  String get bgLaterFilterTip => 'Geser ke kanan. Filter ini bekerja setelah filter di kanannya.';

  @override
  String get bgCopy => 'Gandakan';

  @override
  String get bgCopyTip => 'Gandakan. Menambah salinan di sebelah bagian ini. Ctrl+Z menghapusnya.';

  @override
  String get bgShuffle => 'Acak pengaturan';

  @override
  String get bgShuffleTip =>
      'Acak pengaturan. Memberi bagian ini pengaturan lain secara acak. Ctrl+Z mengembalikan yang lama.';

  @override
  String get bgReset => 'Kembalikan awal';

  @override
  String get bgResetTip =>
      'Kembalikan awal. Memberi bagian ini pengaturan awalnya lagi. Ctrl+Z mengembalikan pengaturan Anda.';

  @override
  String get bgRemove => 'Hapus';

  @override
  String get bgRemoveTip => 'Hapus. Mengeluarkan bagian ini dari latar. Ctrl+Z mengembalikannya.';

  @override
  String get bgStyle => 'Gaya';

  @override
  String get bgMood => 'Suasana';

  @override
  String bgMoodsAll(int n) {
    return 'Semua $n suasana';
  }

  @override
  String get bgMoodsAllTip => 'Semua suasana. Menampilkan juga suasana untuk masa lain. Latar tidak berubah.';

  @override
  String get bgMoodsFewer => 'Tampilkan lebih sedikit';

  @override
  String get bgMoodsFewerTip =>
      'Tampilkan lebih sedikit. Hanya menampilkan suasana yang cocok dengan objek ini. Latar tidak berubah.';

  @override
  String get bgLighting => 'Cahaya';

  @override
  String get bgShape => 'Bentuk';

  @override
  String get bgPlace => 'Letak';

  @override
  String get bgMotion => 'Gerak';

  @override
  String get bgLook => 'Tampilan';

  @override
  String get bgSettings => 'Pengaturan';

  @override
  String get bgPicture => 'Gambar';

  @override
  String get bgPicturesHint => 'Ini gambar dari pustaka media Anda.';

  @override
  String get bgPicturesNone => 'Pustaka media Anda belum berisi gambar. Impor gambar di Pustaka, lalu kembali ke sini.';

  @override
  String get bgLightFromTip => 'Arah cahaya. Cahaya datang dari kiri, dari atas, atau dari kanan.';

  @override
  String get bgLightBehindTip => 'Cahaya belakang. Nilai besar membuat objek gelap dengan cahaya di sekelilingnya.';

  @override
  String get bgFollowTip =>
      'Ikut warna latar. Nilai kecil mempertahankan warna asli objek. Nilai besar memberinya warna latar.';

  @override
  String get bgFromLeft => 'Kiri';

  @override
  String get bgFromAbove => 'Atas';

  @override
  String get bgFromRight => 'Kanan';

  @override
  String get bgSilhouette => 'Gelap';

  @override
  String get bgArrange => 'Ganti susunan';

  @override
  String get bgArrangeTip => 'Ganti susunan. Menata ulang bagian-bagian pola ini. Pengaturan lain tetap.';

  @override
  String get bgPlaceCentre => 'Tengah';

  @override
  String get bgPlaceLeft => 'Kiri';

  @override
  String get bgPlaceRight => 'Kanan';

  @override
  String get bgPlaceLarge => 'Besar';

  @override
  String get bgPlaceBelow => 'Dari bawah';

  @override
  String get bgPlaceAbove => 'Kecil di atas';

  @override
  String get bgFlip => 'Balik kiri dan kanan';

  @override
  String get bgFlipTip => 'Balik kiri dan kanan. Mencerminkan objek ini. Klik lagi untuk mengembalikannya.';

  @override
  String get bgScale => 'Ukuran';

  @override
  String get bgScaleTip => 'Ukuran. Anda juga bisa memutar roda mouse di atas pratinjau.';

  @override
  String get bgScalePattern => 'Ukuran pola';

  @override
  String get bgScalePatternTip =>
      'Ukuran pola. Memperbesar atau memperkecil seluruh pola. Anda juga bisa memutar roda mouse di atas pratinjau.';

  @override
  String get bgTurn => 'Putar';

  @override
  String get bgAcross => 'Kiri, kanan';

  @override
  String get bgUp => 'Atas, bawah';

  @override
  String get bgDragTip => 'Letak. Anda juga bisa menyeret pratinjau.';

  @override
  String get bgLean => 'Rebah ke belakang';

  @override
  String get bgLeanTip => 'Rebah ke belakang. Merebahkan lapisan seperti lantai.';

  @override
  String get bgTilt => 'Putar ke samping';

  @override
  String get bgTiltTip => 'Putar ke samping. Memutar lapisan seperti pintu yang terbuka.';

  @override
  String get bgRepeat => 'Jumlah berjajar';

  @override
  String get bgRepeatTip => 'Jumlah berjajar. Menampilkan lapisan ini beberapa kali dalam satu baris.';

  @override
  String get bgArea => 'Bagian layar';

  @override
  String get bgAreaTip => 'Bagian layar. Lapisan hanya terlihat di bagian layar ini.';

  @override
  String get bgAreaAll => 'Seluruh layar';

  @override
  String get bgAreaTop => 'Atas';

  @override
  String get bgAreaBottom => 'Bawah';

  @override
  String get bgAreaEdge => 'Tepi';

  @override
  String get bgAreaMiddle => 'Tengah';

  @override
  String get bgSpeed => 'Laju';

  @override
  String get bgSpeedTip => 'Laju. Nilai 0 membuat bagian ini diam.';

  @override
  String get bgWarp => 'Efek cair';

  @override
  String get bgWarpTip => 'Efek cair. Membuat pola meliuk seperti air.';

  @override
  String get bgWarpSize => 'Ukuran liukan';

  @override
  String get bgWarpSizeTip => 'Ukuran liukan. Mengatur besar kecilnya efek cair.';

  @override
  String get bgLight => 'Kecerahan';

  @override
  String get bgContrast => 'Kontras';

  @override
  String get bgOpacity => 'Opasitas';

  @override
  String get bgOpacityTip => 'Opasitas. Nilai kecil membuat lapisan di belakangnya terlihat.';

  @override
  String get bgBlend => 'Campuran dengan lapisan belakang';

  @override
  String get bgBlendTip =>
      'Campuran dengan lapisan belakang. Mengatur cara lapisan ini menutupi lapisan di belakangnya. Ctrl+Z mengembalikan pilihan lama.';

  @override
  String get bgBlendCover => 'Normal';

  @override
  String get bgBlendAdd => 'Tambah cahaya';

  @override
  String get bgBlendScreen => 'Cahaya lembut';

  @override
  String get bgBlendDarken => 'Gelapkan';

  @override
  String get bgBlendDifference => 'Selisih warna';

  @override
  String get bgBlendContrast => 'Pertegas';

  @override
  String get bgShownIn => 'Tampil saat';

  @override
  String get bgShownInTip =>
      'Tampil saat. Lapisan hanya terlihat di bagian lagu ini. Ctrl+Z mengembalikan pilihan lama.';

  @override
  String get bgWholeSong => 'Seluruh lagu';

  @override
  String get bgSecond => 'Warna selingan';

  @override
  String get bgSecondTip => 'Warna selingan. Mengatur seberapa banyak warna selingan muncul di antara warna utama.';

  @override
  String get bgOwn => 'Warna sendiri untuk lapisan ini';

  @override
  String get bgOwnTip => 'Warna sendiri untuk lapisan ini. Warna lapisan tetap sama saat warna latar berubah.';

  @override
  String get bgToneGround => 'Dasar';

  @override
  String get bgToneDark => 'Redup';

  @override
  String get bgToneMain => 'Utama';

  @override
  String get bgToneLight => 'Terang';

  @override
  String get bgToneSecond => 'Selingan';

  @override
  String get bgColoursOf => 'Warna latar';

  @override
  String get bgPalette => 'Paduan warna';

  @override
  String get bgAdjust => 'Atur sendiri';

  @override
  String get bgHue => 'Geser warna';

  @override
  String get bgHueTip => 'Geser warna. Mengubah semua warna sekaligus.';

  @override
  String get bgWholeOf => 'Keseluruhan latar';

  @override
  String get bgSaturation => 'Kekuatan warna';

  @override
  String get bgSaturationTip => 'Kekuatan warna. Nilai 0 membuat latar hitam putih.';

  @override
  String get bgWarmth => 'Kehangatan';

  @override
  String get bgWarmthTip => 'Kehangatan. Ke kiri lebih biru. Ke kanan lebih kuning.';

  @override
  String get bgGlow => 'Pendar';

  @override
  String get bgGlowTip => 'Pendar. Cahaya menyebar dari bagian yang terang.';

  @override
  String get bgGlowSize => 'Luas pendar';

  @override
  String get bgEdge => 'Gelap di tepi';

  @override
  String get bgGrain => 'Bintik halus';

  @override
  String get bgGrainTip => 'Bintik halus. Mencegah garis pada warna gelap di layar LED.';

  @override
  String get bgSpeedAll => 'Laju';

  @override
  String get bgSpeedAllTip => 'Laju. Mempercepat atau memperlambat seluruh latar.';

  @override
  String get bgSongParts => 'Bagian lagu';

  @override
  String get bgSongPartsHint => 'Latar bisa lebih hidup saat reff dan bridge.';

  @override
  String get bgRiseChorus => 'Lebih hidup saat reff';

  @override
  String get bgRiseBridge => 'Lebih hidup saat bridge';

  @override
  String get bgRiseTip => 'Lebih hidup. Mengatur seberapa jauh cahaya, pendar, dan laju naik di bagian lagu ini.';

  @override
  String get bgChorusColour => 'Warna saat reff';

  @override
  String get bgChorusColourTip =>
      'Warna saat reff. Latar perlahan berganti ke warna ini saat reff. Ctrl+Z mengembalikan pilihan lama.';

  @override
  String get bgChorusSame => 'Sama dengan bait';

  @override
  String get bgLyrics => 'Lirik';

  @override
  String get bgProtect => 'Peredup di belakang lirik';

  @override
  String get bgProtectTip => 'Peredup di belakang lirik. Menjaga lirik putih mudah dibaca di atas pola yang terang.';

  @override
  String get bgSliderReset => 'Klik dua kali pada garis untuk kembali ke nilai awal.';

  @override
  String get bgMoveItself => 'Bergerak sendiri';

  @override
  String get bgMoveOnTip => 'Bergerak sendiri. Nilainya berayun di antara dua batas selama latar berjalan.';

  @override
  String get bgMoveOffTip => 'Bergerak sendiri. Klik untuk menghentikan gerakan dan memakai satu nilai.';

  @override
  String get bgMoveSwing => 'Bolak-balik';

  @override
  String get bgMoveSwingTip => 'Bolak-balik. Nilainya bergerak ke batas, lalu kembali.';

  @override
  String get bgMoveRound => 'Berputar terus';

  @override
  String get bgMoveRoundTip => 'Berputar terus. Lapisan berputar ke satu arah tanpa berhenti.';

  @override
  String get bgMoveTo => 'Sampai';

  @override
  String get bgMoveToTip => 'Sampai. Batas lain dari gerakan ini.';

  @override
  String get bgMoveTurn => 'Satu putaran';

  @override
  String get bgMoveEvery => 'Satu ayunan';

  @override
  String get bgMoveEveryTip => 'Waktu. Mengatur lama satu gerakan penuh.';

  @override
  String get bgGone => 'Latar yang dihapus';

  @override
  String get bgStateLiveSaved => 'Tersimpan dan sudah tampil di layar.';

  @override
  String get bgInUse => 'Dipakai sekarang';

  @override
  String get bgUsedHere => 'sudah memakai latar ini';

  @override
  String get bgLeaveSave => 'Simpan dan tutup';

  @override
  String get bgLeaveSaveTip => 'Simpan dan tutup. Menyimpan latar ini di pustaka Anda. Pembuat latar lalu tertutup.';

  @override
  String bgRestored(String name) {
    return 'Dikembalikan: $name';
  }

  @override
  String get bgDeleteLive => 'Latar ini sedang tayang. Tampilkan latar lain dulu, lalu hapus.';

  @override
  String get bgGoneNotice => 'Latar ini sudah tidak ada di pustaka. Lagu memakai latar otomatis.';

  @override
  String get bgUseInSong => 'Pakai di lagu';

  @override
  String get bgUseInSongTip =>
      'Pakai di lagu. Pilih lagu di rundown yang terbuka. Lagu itu lalu memakai latar ini. Ctrl+Z mengembalikan yang sebelumnya.';

  @override
  String get bgFindSong => 'Cari lagu';

  @override
  String bgUsedIn(String name) {
    return 'Dipakai di: $name';
  }

  @override
  String get bgTurnBlock => 'Putaran dan pengulangan';

  @override
  String get bgMaker => 'Pembuat latar';

  @override
  String get bgAutoTip => 'Otomatis. Latar mengikuti lirik lagu. Pilih latar lain untuk menggantinya.';

  @override
  String get bgFollowCardTip =>
      'Ikuti kartu lagu. Slide ini memakai latar dari kartunya. Pilih latar lain untuk menggantinya.';

  @override
  String get bgContentTip => 'Ikuti isi. Memakai latar dari kartu atau slide. Pilih latar lain untuk menggantinya.';

  @override
  String get bgOffTip => 'Tanpa latar. Kata-kata tetap tampil di layar kosong. Pilih latar lain untuk memakainya lagi.';

  @override
  String get bgSolidTip =>
      'Warna. Mengisi layar dengan satu warna yang diatur di bawah pilihan ini. Pilih latar lain untuk menggantinya.';

  @override
  String get bgNoDefaultTip =>
      'Tidak ada. Layar tetap hitam selama belum ada latar yang tayang. Pilih satu latar untuk mengisinya.';

  @override
  String get bgPickCard => 'Klik latar untuk memakainya di kartu ini. Lagu lain tidak berubah.';

  @override
  String get bgStartOther => 'Mulai dari latar lain';

  @override
  String get bgStartOtherTip =>
      'Mulai dari latar lain. Membuka latar siap pakai di bawah. Hasil kerja Anda tetap ada sampai Anda memilih.';

  @override
  String get bgStartShut => 'Tutup daftar';

  @override
  String get bgStartShutTip => 'Tutup daftar. Pratinjau menjadi lebih besar. Hasil kerja Anda tetap ada.';

  @override
  String get bgLayerMore =>
      'Tindakan lain untuk lapisan ini. Membuka menu untuk menggeser, menggandakan, atau mengembalikannya.';

  @override
  String get bgFilterMore =>
      'Tindakan lain untuk filter ini. Membuka menu untuk menggeser, menggandakan, atau mengembalikannya.';

  @override
  String bgSeconds(int n) {
    return '$n dtk';
  }

  @override
  String get bgStateOnAir => 'Sedang tayang';

  @override
  String get bgStateLive => 'Belum disimpan. Menyimpan langsung mengubah layar.';

  @override
  String get bgLeaveBodyLive =>
      'Latar ini sedang tayang. Menyimpannya langsung mengubah layar. Jika dibuang, perubahan Anda hilang.';

  @override
  String bgFor(String name) {
    return 'Latar · $name';
  }

  @override
  String get bgFindClear => 'Hapus pencarian';

  @override
  String get bgFindClearTip => 'Hapus pencarian. Menampilkan semua pilihan lagi.';

  @override
  String get bgCategoryTip => 'Kategori. Hanya menampilkan satu kelompok. Latar tidak berubah.';

  @override
  String bgDeleteUsedTitle(String name) {
    return 'Hapus “$name”?';
  }

  @override
  String bgDeleteUsedBody(String names) {
    return 'Dipakai di: $names. Setelah dihapus, lagu itu memakai latar otomatis. Ctrl+Z mengembalikannya.';
  }

  @override
  String get bgNone => 'Tidak ada yang cocok. Coba kata yang lebih pendek.';

  @override
  String get bgBack => 'Kembali ke Latar';

  @override
  String get bgFindName => 'Cari latar';

  @override
  String get bgMoodWhole => 'Suasana seluruh latar';

  @override
  String get bgPickLive =>
      'Klik latar untuk memakainya di kartu ini. Kartu ini sedang tayang: latar baru tampil mulai slide berikutnya.';

  @override
  String bgSongChanged(String name) {
    return 'Latar diganti: $name';
  }

  @override
  String get bgSymbol => 'Lambang';

  @override
  String get bgHard => 'Lirik sulit dibaca';

  @override
  String get bgClear => 'Perjelas lirik';

  @override
  String get bgClearTip => 'Perjelas lirik. Meredupkan latar di belakang lirik secukupnya. Ctrl+Z mengembalikannya.';

  @override
  String get bgShadeTip =>
      'Peredup di belakang lirik. Nilai kecil menampilkan lebih banyak gambar. Nilai besar membuat lirik lebih mudah dibaca.';

  @override
  String get setLicense => 'Perangkat lunak bebas berlisensi GNU GPL-3.0.';

  @override
  String get setSourceCode => 'Buka kode sumber di GitHub dengan browser';

  @override
  String get songImport => 'Impor lagu';

  @override
  String get songImportTip =>
      'Impor lagu. Membuka jendela untuk menambahkan lagu dari program lain. Tidak ada yang berubah sampai Anda memilih sumbernya.';

  @override
  String get songImportHint => 'Menambahkan lagu dari program lama Anda ke pustaka ini. Lagu yang sudah ada dilewati.';

  @override
  String get songImportLooking => 'Mencari lagu di komputer ini…';

  @override
  String get songImportHere => 'Ditemukan di komputer ini';

  @override
  String songImportFrom(String name, num n) {
    return 'Impor $n lagu dari $name';
  }

  @override
  String songImportFromTip(String name) {
    return 'Impor dari $name. Menambahkan lagunya ke pustaka. Booth menyimpan cadangan lebih dulu, dan layar tidak berubah.';
  }

  @override
  String get songImportElsewhere => 'Dari tempat lain';

  @override
  String get importFiles => 'Pilih berkas';

  @override
  String get importFolder => 'Pilih folder';

  @override
  String get songImportFilesTip =>
      'Pilih berkas. Membuka jendela berkas komputer ini, lalu menambahkan lagu di dalamnya. Booth menyimpan cadangan lebih dulu, dan layar tidak berubah.';

  @override
  String get songImportFolderTip =>
      'Pilih folder. Membuka jendela folder komputer ini, lalu menambahkan semua lagu di folder itu. Booth menyimpan cadangan lebih dulu, dan layar tidak berubah.';

  @override
  String songImporting(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n lagu sudah ditambahkan…',
      zero: 'Membaca lagu…',
    );
    return '$_temp0';
  }

  @override
  String get songImportCanClose => 'Anda boleh menutup jendela ini. Impor tetap berjalan, dan layar tidak berubah.';

  @override
  String songImportDone(int n) {
    return '$n lagu ditambahkan ke pustaka';
  }

  @override
  String get songImportNothing => 'Tidak ada lagu yang ditemukan';

  @override
  String get songImportNothingHint => 'Pilih berkas atau folder tempat program lain menyimpan lagunya.';

  @override
  String songImportAll(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: 'Semua $n lagu sudah ada di pustaka',
      one: 'Lagu ini sudah ada di pustaka',
    );
    return '$_temp0';
  }

  @override
  String songImportAlready(int n) {
    return '$n lagu sudah ada di pustaka.';
  }

  @override
  String songImportUnread(int n) {
    return '$n berkas tidak dapat dibaca:';
  }

  @override
  String get songImportBackup => 'Pustaka sebelum impor tersimpan sebagai cadangan di Pengaturan > Impor dan cadangan.';

  @override
  String get songImportMore => 'Impor lagu lagi';

  @override
  String get songImportMoreTip =>
      'Impor lagu lagi. Menampilkan sumbernya lagi. Lagu yang sudah ditambahkan tetap ada di pustaka.';

  @override
  String get songImportStopped =>
      'Impor terhenti. Lagu yang sudah ditambahkan tetap ada di pustaka. Impor lagi untuk menambahkan sisanya.';

  @override
  String get setProPresenterReplaces => 'Mengganti seluruh pustaka Anda.';

  @override
  String get bibles => 'Terjemahan Alkitab';

  @override
  String biblesBuiltIn(String names) {
    return 'Bawaan aplikasi: $names';
  }

  @override
  String get biblesNone => 'Belum ada terjemahan. Tambahkan satu untuk menayangkan ayat Alkitab.';

  @override
  String get bibleAdd => 'Tambah terjemahan';

  @override
  String get bibleAddTip =>
      'Tambah terjemahan. Membuka jendela untuk menambahkan Alkitab dari berkas. Tidak ada yang berubah sampai Anda menyimpan.';

  @override
  String get bibleAddHint => 'Pilih berkas Alkitab yang boleh dipakai gereja Anda.';

  @override
  String get bibleFile => 'Pilih berkas';

  @override
  String get bibleFileTip =>
      'Pilih berkas. Membuka jendela berkas komputer ini, lalu menampilkan isinya. Tidak ada yang berubah sampai Anda menyimpan.';

  @override
  String get bibleFolderTip =>
      'Pilih folder. Membuka jendela folder komputer ini, lalu menampilkan kitab yang ada di dalamnya. Tidak ada yang berubah sampai Anda menyimpan.';

  @override
  String get bibleReading => 'Membaca Alkitab…';

  @override
  String get bibleSaving => 'Menyimpan Alkitab…';

  @override
  String get bibleName => 'Nama';

  @override
  String get bibleShort => 'Singkatan';

  @override
  String get bibleShortHint =>
      'Paling banyak 12 huruf dan angka, misalnya TB2. Bisa tampil setelah nama ayat di layar.';

  @override
  String get bibleLanguage => 'Bahasa';

  @override
  String get bibleOtherLanguage => 'Bahasa lain';

  @override
  String get bibleCopyright => 'Hak cipta';

  @override
  String bibleBooks(int n) {
    return '$n kitab';
  }

  @override
  String get bibleSaveTip =>
      'Tambah terjemahan. Menyimpan Alkitab ini di komputer booth untuk ayat Anda. Layar tidak berubah.';

  @override
  String bibleReplaces(String name) {
    return '$name sudah ada di daftar Anda. Kalau disimpan, berkas ini menggantikannya.';
  }

  @override
  String bibleExists(String name) {
    return '$name sudah dipakai. Pilih singkatan lain, paling banyak 12 huruf dan angka, misalnya TB2.';
  }

  @override
  String get bibleUnreadable =>
      'myPresenter tidak menemukan Alkitab di sini. Pilih berkas OSIS, Zefania, OpenSong, USFM, atau JSON.';

  @override
  String get bibleNotSaved => 'Alkitab belum tersimpan. Coba lagi.';

  @override
  String get bibleRemove => 'Hapus terjemahan';

  @override
  String bibleRemoveTip(String name) {
    return 'Hapus $name. Bertanya dulu, lalu menghapus terjemahan ini dari komputer booth. Ayat di rundown Anda tetap ada.';
  }

  @override
  String bibleRemoveTitle(String name) {
    return 'Hapus $name?';
  }

  @override
  String get bibleRemoveBody =>
      'Ayat yang sudah ada di rundown tetap ada. Untuk memakai terjemahan ini lagi, tambahkan lagi berkasnya.';

  @override
  String get frLibSongs => 'Impor lagu dari program lain';

  @override
  String get frLibSongsBody =>
      'Dari OpenLP, EasyWorship, FreeShow, OpenSong, OpenLyrics, atau ChordPro. Impornya di langkah terakhir.';

  @override
  String frLibSongsFound(String names) {
    return 'Ditemukan di komputer ini: $names. Impornya di langkah terakhir.';
  }

  @override
  String get setMove => 'Pindah dari program lain';

  @override
  String get findSongImport =>
      'impor lagu openlp easyworship freeshow opensong openlyrics chordpro propresenter pro6 pindah program lain';

  @override
  String get findBibleImport => 'impor alkitab terjemahan versi osis zefania usfm ayat';

  @override
  String songImportCount(int n) {
    return '$n lagu';
  }

  @override
  String songImportTitles(String titles) {
    return '$titles, dan lainnya';
  }

  @override
  String get songImportWhat => 'Tempat program lain menyimpan lagu';

  @override
  String get songImportWhatOpenLP => 'Berkas songs.sqlite di %APPDATA%\\openlp\\data\\songs';

  @override
  String get songImportWhatEasyWorship => 'Folder Public Documents\\Softouch\\EasyWorship';

  @override
  String get songImportWhatFreeShow => 'Folder Documents\\FreeShow\\Shows';

  @override
  String get songImportWhatOpenSong => 'Folder Documents\\OpenSong\\Songs';

  @override
  String get songImportWhatProPresenter6 => 'Folder Documents\\ProPresenter6';

  @override
  String get songImportWhatProPresenter7 => 'Berkas .pro di Documents\\ProPresenter\\Libraries';

  @override
  String get songImportWhatFiles => 'Berkas lagunya, atau folder yang berisi semuanya';

  @override
  String songImportOf(int n, int all) {
    return '$n dari $all lagu';
  }

  @override
  String get songImportUnreadHelp =>
      'Berkas ini rusak atau tidak berisi lirik. Ekspor lagi lagunya dari program lama, atau tempel liriknya lewat Buat lagu.';

  @override
  String get setMoveSongs => 'Lagu dari program lain';

  @override
  String get setMoveSongsHint =>
      'Menambah lagu dari OpenLP, EasyWorship, FreeShow, OpenSong, OpenLyrics, dan ChordPro. Pustaka Anda tetap ada.';

  @override
  String get bibleFormats =>
      'Bisa berkas .xml, .usfm, .sfm, atau .json: OSIS, Zefania, OpenSong, dan USFM. Kalau tiap kitab punya berkas sendiri, pilih foldernya.';

  @override
  String bibleSomeBooks(int n) {
    return 'Hanya $n dari 66 kitab';
  }

  @override
  String get bibleOther => 'Pilih berkas lain';

  @override
  String get bibleOtherTip =>
      'Pilih berkas lain. Kembali ke langkah pertama untuk memilih berkasnya. Tidak ada yang disimpan.';

  @override
  String get bibleNotRemoved => 'Terjemahan belum terhapus. Coba lagi.';

  @override
  String songImportDoneUnread(int n, int files) {
    return '$n lagu ditambahkan, $files berkas tidak dapat dibaca. Buka Impor lagu lagi untuk melihat daftarnya.';
  }

  @override
  String songImportNoneNew(String name) {
    return '$name: semua lagunya sudah ada di pustaka.';
  }

  @override
  String get setControllers => 'MIDI dan OSC';

  @override
  String get findControllers => 'pedal kaki pad keyboard pengendali tombol nada program change Ableton QLab TouchOSC';

  @override
  String get ctlMidi => 'MIDI';

  @override
  String get ctlLead =>
      'Pedal, pad, atau keyboard MIDI bisa mengganti slide. Sambungkan ke komputer ini, lalu pilih di sini.';

  @override
  String get ctlLooking => 'Mencari alat MIDI';

  @override
  String get ctlDevice => 'Alat MIDI';

  @override
  String get ctlDeviceTip =>
      'Alat MIDI. Memilih alat yang mengganti slide. Pilih “Tidak ada” jika tidak memakai alat. Pilihan ini tidak mengubah layar.';

  @override
  String get ctlNoMidi => 'MIDI bisa dipakai di komputer booth dengan Windows atau macOS.';

  @override
  String get ctlNoDevice => 'Belum ada alat MIDI. Alat yang baru disambungkan akan muncul sendiri di sini.';

  @override
  String get ctlLost =>
      'Alat ini tidak tersambung. Periksa kabelnya. Tombolnya berfungsi lagi setelah alat tersambung.';

  @override
  String get ctlPress => 'Tekan tombol di alat MIDI. Namanya muncul di sini.';

  @override
  String get ctlHeld =>
      'Selama halaman ini terbuka, alat MIDI dan pesan OSC tidak mengubah layar. Pintasan keyboard tetap berfungsi.';

  @override
  String ctlNote(String n) {
    return 'Nada $n';
  }

  @override
  String ctlProgram(String n) {
    return 'Program change $n';
  }

  @override
  String ctlControl(String n) {
    return 'Kontrol $n';
  }

  @override
  String get ctlChoose => 'Pilih fungsinya';

  @override
  String get ctlAction => 'Fungsi tombol ini';

  @override
  String get ctlActionTip =>
      'Fungsi tombol ini. Memilih tindakan untuk tombol ini. Tombolnya berfungsi setelah halaman ini ditutup. Pilihan ini tidak mengubah layar.';

  @override
  String get ctlRemove => 'Hapus fungsi ini';

  @override
  String get ctlRemoveTip =>
      'Hapus fungsi ini. Tombol di alat itu lalu tidak berfungsi. Tekan lagi tombolnya untuk memilih fungsi baru.';

  @override
  String get ctlNextCard => 'Kartu berikutnya';

  @override
  String get ctlPreviousCard => 'Kartu sebelumnya';

  @override
  String get ctlSlides => 'Satu tombol untuk tiap slide, mulai dari slide 1';

  @override
  String ctlSection(String name) {
    return '$name berikutnya';
  }

  @override
  String get ctlOsc => 'OSC';

  @override
  String get ctlOscLead =>
      'Program lain dan tablet di jaringan bisa mengganti slide dengan pesan OSC, misalnya QLab atau TouchOSC. Jika ini aktif, semua perangkat di jaringan ini bisa mengubah layar.';

  @override
  String get ctlOscOn => 'Terima pesan OSC';

  @override
  String get ctlOscPort => 'Port UDP';

  @override
  String get ctlOscTaken =>
      'Program lain di komputer ini memakai port ini. Pilih port lain di sini dan di program yang mengirim.';

  @override
  String get ctlSustain => 'Pedal sustain (kontrol 64)';

  @override
  String get ctlChorus => 'Chorus (Reff)';

  @override
  String ctlSlide(String n) {
    return 'Slide $n';
  }

  @override
  String get ctlOscNone => 'Belum ada';

  @override
  String get ctlOscLast => 'Pesan terakhir';

  @override
  String ctlOscUnknown(String text) {
    return 'myPresenter tidak mengenal pesan terakhir: $text';
  }

  @override
  String get ctlOscGuide => 'Semua pesan OSC';

  @override
  String get ctlPick => 'Pilih alat Anda';

  @override
  String ctlNotes(String a, String b) {
    return 'Nada $a sampai $b';
  }

  @override
  String ctlPrograms(String a, String b) {
    return 'Program change $a sampai $b';
  }

  @override
  String get ctlOscAddress => 'Alamat komputer ini';

  @override
  String get ctlOscNoNetwork => 'Komputer ini tidak tersambung ke jaringan.';

  @override
  String get setMore => 'Koneksi lain';

  @override
  String get setCameras => 'Kamera';

  @override
  String get findCameras => 'kamera video capture HDMI USB NDI webcam';

  @override
  String get camLead =>
      'Tambahkan kamera di sini. Lalu pilih kartu lagu di Edit, pilih Latar, dan pilih kameranya di kelompok Kamera.';

  @override
  String get camAddTitle => 'Tambah kamera';

  @override
  String get camAdd => 'Tambah';

  @override
  String get camAddTip => 'Tambah. Memasukkan kamera ini ke pustaka latar. Layar tidak berubah.';

  @override
  String get camOnNetwork => 'Di jaringan (NDI)';

  @override
  String get camOnComputer => 'Tersambung ke komputer ini';

  @override
  String get camLooking => 'Mencari kamera';

  @override
  String get camNone =>
      'Belum ada kamera. Sambungkan kamera atau alat capture ke komputer ini, atau nyalakan sumber NDI di jaringan. Kamera itu akan muncul sendiri di sini.';

  @override
  String get camNoneHere =>
      'Belum ada kamera. Sambungkan kamera atau alat capture ke komputer ini. Kamera itu akan muncul sendiri di sini.';

  @override
  String get camNoMore => 'Tidak ada kamera lain. Kamera yang baru disambungkan akan muncul sendiri di sini.';

  @override
  String get camNoNdi =>
      'Untuk memakai kamera di jaringan, pasang NDI Tools di komputer ini. Lalu tutup myPresenter dan buka lagi.';

  @override
  String get camNameLabel => 'Nama';

  @override
  String get camName => 'Nama kamera';

  @override
  String get camNameNeeded => 'Ketik nama, paling banyak 80 huruf.';

  @override
  String get camSource => 'Sumber';

  @override
  String get camSourceTip =>
      'Sumber. Memilih kamera atau sumber NDI untuk nama ini. Layar yang menampilkannya langsung berubah.';

  @override
  String get camRemove => 'Hapus kamera';

  @override
  String get camRemoveTip =>
      'Hapus kamera. Menghapusnya dari pustaka latar. Lagu yang memakainya menampilkan latar otomatis. Tambahkan kamera yang sama untuk mengembalikannya.';

  @override
  String camRemoveLiveTitle(String name) {
    return 'Hapus kamera $name?';
  }

  @override
  String get camRemoveLiveBody =>
      'Kamera ini sekarang ada di belakang lirik. Liriknya tetap tampil. Lagu dengan kamera ini menampilkan latar otomatisnya. Jika Anda menambahkan kamera yang sama, lagu itu menampilkannya lagi.';

  @override
  String get camWaiting => 'Menunggu gambar';

  @override
  String get camNoPicture => 'Tidak ada gambar';

  @override
  String camShows(String size, String rate) {
    return 'Gambar masuk · $size · $rate frame per detik';
  }

  @override
  String get camCheckSource => 'Tidak ada gambar. Pastikan sumber NDI itu menyala di jaringan.';

  @override
  String get camCheckCable => 'Tidak ada gambar. Periksa kabelnya, lalu tutup program lain yang memakai kamera ini.';

  @override
  String get camGone => 'Kamera yang sudah dihapus';

  @override
  String get camGoneNotice => 'Kamera ini sudah tidak ada di Pengaturan. Lagu ini memakai latar otomatis.';

  @override
  String get camMissingTip =>
      'Tidak ada gambar. Lagu ini menampilkan latar otomatisnya. Membuka halaman Kamera di Pengaturan. Layar tidak berubah.';

  @override
  String get camManage => 'Kelola kamera';

  @override
  String get camManageTip =>
      'Kelola kamera. Menutup jendela ini dan membuka halaman Kamera di Pengaturan. Layar tidak berubah.';

  @override
  String camNamed(String name) {
    return 'Kamera · $name';
  }

  @override
  String camFindSilent(String name) {
    return 'Kamera tanpa gambar · $name. Lagu ini menampilkan latar otomatisnya.';
  }

  @override
  String get camFindGone => 'Kamera untuk latar ini tidak ada di Pengaturan. Lagu ini menampilkan latar otomatisnya.';

  @override
  String healthCamera(String name) {
    return 'Tidak ada gambar dari $name';
  }

  @override
  String get healthCameraEffect => 'Layar menahan gambar terakhir kamera, atau menampilkan latar otomatis lagu.';

  @override
  String get healthCameraSteps =>
      'Pastikan kameranya menyala.\nPeriksa kabel atau jaringannya.\nBuka Pengaturan, Kamera untuk melihat gambarnya.';
}
