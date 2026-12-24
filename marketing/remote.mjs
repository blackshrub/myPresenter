// Public help and data handling for the companion app. No account or JavaScript required.
import { remoteLinks } from './features-page.mjs'
export function remotePage(lang) {
  const id = lang === 'id'
  const t = (indonesian, english) => id ? indonesian : english
  const title = t('Bantuan dan privasi', 'Help and privacy')
  const contact = '<a href="mailto:privacy@gerejaku.org?subject=myPresenter%20Remote">privacy@gerejaku.org</a>'
  return `<!doctype html>
<html lang="${lang}">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width,initial-scale=1">
  <title>${title} · myPresenter Remote</title>
  <meta name="description" content="${t('Cara memakai myPresenter Remote di Android, iPhone, dan browser: masuk dengan kode, mengirim materi, dan mengganti slide saat giliran Anda. Juga privasi data Anda.','How to use myPresenter Remote on Android, iPhone and in the browser: enter your code, send your slides and move them on your turn. And how it treats your data.')}">
  <link rel="canonical" href="https://mypresenter.gkbj.org${t('/id/remote/','/remote/')}">
  <link rel="alternate" hreflang="id" href="https://mypresenter.gkbj.org/id/remote/">
  <link rel="alternate" hreflang="en" href="https://mypresenter.gkbj.org/remote/">
  <style>
    @font-face{font-family:Inter;src:url(/assets/inter.woff2) format("woff2");font-display:swap}
    *{box-sizing:border-box}
    body{margin:0 auto;padding:0 clamp(18px,5vw,42px) 56px;max-width:810px;font:1rem/1.65 Inter,system-ui,sans-serif;color:#314054;background:#fbfcfe;overflow-wrap:anywhere}
    header,nav{display:flex;gap:8px 20px;flex-wrap:wrap;align-items:center}
    header{padding:18px 0;justify-content:space-between;border-bottom:1px solid #dce3eb}
    header strong{display:inline-flex;align-items:center;gap:10px;color:#122c43;letter-spacing:-.035em}
    img{border-radius:8px}a{color:#075aa9;text-underline-offset:.22em}
    header a,nav a{display:inline-block;line-height:1.35;padding:10px 0}
    a:focus-visible,summary:focus-visible{outline:3px solid #006abe;outline-offset:4px;border-radius:3px}
    h1,h2,h3,summary{color:#152a40;line-height:1.25}
    h1{font-size:clamp(2rem,6vw,3.1rem);letter-spacing:-.05em;margin:1em 0 .4em}
    h2{font-size:1.6rem;letter-spacing:-.035em;margin:0 0 18px}
    h3{font-size:1.06rem;margin:1.6em 0 .4em}
    p{margin:.4em 0 1em}section{margin-top:2rem;border-top:1px solid #dce3eb;padding-top:2rem}
    summary{cursor:pointer;padding:16px 0;font-weight:650}details+details{border-top:1px solid #e1e6ed}
    small{color:#52647a}
  </style>
</head>
<body>
  <header><strong><img src="/assets/icon-256.png" width="32" height="32" alt="">myPresenter Remote</strong>
    <a href="${t('/remote/','/id/remote/')}" lang="${t('en','id')}">${t('English','Bahasa Indonesia')}</a>
  </header>
  <main>
    <h1>${title}</h1>
    <p>${t('Siapkan materi, ikuti rundown, dan kendalikan slide saat giliran Anda tiba. Minta kode undangan kepada operator myPresenter acara Anda.', 'Prepare your slides, follow the rundown and control your presentation when it is your turn. Ask the event operator for a myPresenter invitation code.')}</p>
    <p>${remoteLinks(lang)}.</p>
    <nav><a href="#help">${t('Pertanyaan umum','Common questions')}</a><a href="#privacy">${t('Privasi','Privacy')}</a><a href="#contact">${t('Hubungi kami','Contact us')}</a></nav>
    <section id="help">
      <h2>${t('Menggunakan Remote','Using Remote')}</h2>
      <details open><summary>${t('Bagaimana cara bergabung?', 'How do I join?')}</summary>
        <p>${t('Pilih Tambah acara. Masukkan empat karakter kode undangan atau pindai QR. Anda tidak perlu membuat akun. Jangan bagikan kode kepada orang lain.', 'Select Add event. Enter the four-character invitation code or scan the QR code. You do not need an account. Keep your invitation private.')}</p></details>
      <details><summary>${t('Mengapa unggahan atau kontrol slide belum muncul?', 'Why can’t I upload or control slides yet?')}</summary>
        <p>${t('Speaker Remote di desktop dan myPlan memberi kode yang sama untuk kartu presentasi Anda. Kirim materi sebelum Live atau setelah operator memilih End Live. Saat Live, kontrol muncul ketika presentasi Anda tayang.', 'Desktop and myPlan share one speaker code for your presentation card. Send files before the event goes live or after the operator selects End Live. Controls appear when your presentation is on screen.')}</p></details>
      <details><summary>${t('Bagaimana jika koneksi terputus?', 'What if I lose my connection?')}</summary>
        <p>${t('Tetap di halaman presentasi. Periksa Wi-Fi atau data seluler. Tunggu sampai nomor slide sesuai dengan layar di ruangan sebelum melanjutkan. Minta operator memindahkan slide bila diperlukan.', 'Stay on the presentation screen. Check Wi-Fi or cellular data. Wait for the slide number to match the room display before you continue. Ask the operator to advance the slides if needed.')}</p></details>
    </section>
    <section id="privacy">
      <h2>${t('Kebijakan privasi','Privacy policy')}</h2>
      <small>${t('Berlaku 16 Desember 2026','Effective 16 December 2026')}</small>
      <h3>${t('Undangan dan perangkat','Invitations and devices')}</h3>
      <p>${t('GKBJ Taman Kencana mengelola myPresenter Remote. Aplikasi menyimpan pengenal acak, pilihan bahasa, dan ringkasan acara di perangkat. Server menghubungkan undangan dengan perangkat untuk memberikan akses, menyinkronkan status acara, dan meneruskan perintah slide. Catatan latihan disimpan di perangkat.', 'GKBJ Taman Kencana operates myPresenter Remote. The app stores a random identifier, language choice and event summaries on your device. The server pairs the invitation with your device to grant access, synchronize event status and relay slide commands. Rehearsal notes are stored on your device.')}</p>
      <h3>${t('Kamera dan materi','Camera and files')}</h3>
      <p>${t('Aplikasi memakai kamera atau gambar QR yang Anda pilih untuk membaca kode. Jika Anda mengirim materi, layanan menerima berkas atau tautan yang Anda pilih agar tim penyelenggara dapat menyiapkan dan menayangkannya. Untuk tautan Canva atau Google Drive, layanan menghubungi penyedia tersebut untuk mengambil materi.', 'The app reads a code with your camera or from a QR image you select. When you send material, the service receives the files or links you choose so the event team can prepare and present them. For Canva or Google Drive links, the service contacts that provider to retrieve the material.')}</p>
      <h3>${t('Pemberitahuan opsional','Optional notifications')}</h3>
      <p>${t('Jika diizinkan, layanan menggunakan token notifikasi dan bahasa pilihan Anda untuk mengirim pengingat giliran melalui Expo serta layanan Apple atau Google. Pengingat tidak menyertakan nama pembicara, materi, atau kode undangan. Anda dapat menonaktifkannya di pengaturan perangkat.', 'With your permission, the service uses a push token and your language choice to send reminders through Expo and Apple or Google notification services. Reminders do not contain your name, slides or invitation code. You can turn them off in device settings.')}</p>
      <h3>${t('Keamanan dan pembaruan','Security and updates')}</h3>
      <p>${t('Layanan membatasi percobaan kode dari alamat jaringan yang sama untuk mencegah penyalahgunaan. Aplikasi memeriksa pembaruan melalui Expo. Jika aplikasi gagal dimulai, pemeriksaan berikutnya dapat menyertakan pesan kesalahan untuk membantu diagnosis.', 'The service limits code attempts from the same network address to prevent misuse. The app checks for updates through Expo. If startup fails, the next check may include an error message to help diagnose the problem.')}</p>
      <h3 id="removal">${t('Penyimpanan dan penghapusan','Retention and removal')}</h3>
      <p>${t('Untuk memutus akses dari ponsel, buka menu acara dan pilih Hapus dari perangkat. Materi yang sudah dikirim tetap berada dalam pengelolaan penyelenggara. Hubungi operator untuk menarik materi atau mencabut undangan.', 'To disconnect your phone, open the event menu and select Remove from device. The organizer retains control of submitted material. Contact the operator to withdraw files or revoke an invitation.')}</p>
      <p>${t('Untuk meminta penghapusan data, kirim email ke alamat di bagian Hubungi kami. Cantumkan nama dan tanggal acara, lalu sebutkan data yang ingin dihapus, misalnya akses perangkat, token notifikasi, atau materi unggahan. Kami mungkin perlu memeriksa permintaan dengan penyelenggara. Hubungi penyelenggara untuk menghapus salinan yang telah mereka unduh.', 'To request deletion, email us at the address under Contact. Include the event name, date and the data you want removed, such as your device pairing, push token or uploaded files. We may need to verify your request with the organizer. Contact the organizer to remove copies they have already downloaded.')}</p>
      <p>${t('Data sesi demo di server terpisah untuk tiap perangkat. Sesi kedaluwarsa satu jam setelah kode demo terakhir dimasukkan. Berkas demo kemudian dihapus secara otomatis.', 'Server-side demo data is separate for each device. Each demo session expires one hour after its code was last entered. The service then automatically removes its demo files.')}</p>
    </section>
    <section id="contact">
      <h2>${t('Hubungi kami','Contact us')}</h2>
      <p>${t('Untuk bantuan teknis atau pertanyaan privasi, hubungi tim GKBJ di ', 'For technical support or privacy questions, contact the GKBJ team at ')}${contact}.</p>
      <p>${t('Sebutkan jenis perangkat dan kendalanya. Jangan sertakan kode akses atau materi pribadi.', 'Include your device type and a description of the problem. Do not send access codes or private material.')}</p>
      <a href="${t('/id/','/')}">myPresenter</a>
    </section>
  </main>
</body></html>`
}
