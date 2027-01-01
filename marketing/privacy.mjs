// The privacy policy of the operator app. winget and other lists link to it. Every line states what the code does:
// core/src/{update,remote,music,free_bibles,help}.rs, core/src/{import,backup}/ and gateway/access.py. Change both together.
import { plan, privacyPages, remotePages } from './addresses.mjs'
import { translate } from './languages.mjs'
import { page, style, trail } from './page.mjs'
const css = style('reading.css')

export function privacyPage({ lang, download }) {
  const t = translate(lang)
  const title = t('Kebijakan privasi', 'Privacy policy')
  const description = t('Data yang disimpan myPresenter di komputer Anda, data yang diterima server kami, dan cara menghapusnya.', 'What myPresenter keeps on your computer, what our server receives, and how to delete it.')
  const contact = '<a href="mailto:privacy@gerejaku.org?subject=myPresenter">privacy@gerejaku.org</a>'
  const crumbs = trail(lang, title, privacyPages[lang])
  return page({ lang, download, paths: privacyPages, title: `${title} | myPresenter`, heading: title, description, css, schema: [crumbs.schema],
    main: `<div class="wrap"><article class="remote">
    ${crumbs.links}
    <h1>${title}</h1>
    <p>${t('Lagu, slide, dan pengaturan Anda tersimpan di komputer Anda. myPresenter tidak memerlukan akun dan tidak mengirim statistik pemakaian atau laporan kerusakan kepada kami.', 'Your songs, slides and settings are stored on your computer. myPresenter needs no account and sends us no usage statistics or crash reports.')}</p>
    <p>${t('Kebijakan ini berlaku untuk myPresenter di Windows, Mac, dan browser. GKBJ Taman Kencana, sebuah gereja di Jakarta, membuat aplikasi ini dan mengelola servernya.', 'This policy covers myPresenter on Windows, on Mac and in the browser. GKBJ Taman Kencana, a church in Jakarta, makes the app and runs its server.')}</p>
    <p class="fine">${t('Berlaku 1 Januari 2027', 'Effective 1 January 2027')}</p>
    <section id="computer">
      <h2>${t('Di komputer Anda', 'On your computer')}</h2>
      <p>${t('Pustaka, rundown, media, pengaturan, dan log tersimpan di folder pengguna Anda:', 'The library, service plans, media, settings and logs are in your user folder:')}</p>
      <ul>
        <li>Windows: <code>%LOCALAPPDATA%\\myPresenter</code></li>
        <li>Mac: <code>~/Library/Application Support/myPresenter</code></li>
      </ul>
      <p>${t('Kamera, sumber NDI, dan suara hanya ditayangkan. myPresenter tidak merekamnya.', 'Cameras, NDI sources and sound are only played. myPresenter does not record them.')}</p>
    </section>
    <section id="server">
      <h2>${t('Di server kami', 'On our server')}</h2>
      <h3>${t('Pembaruan', 'Updates')}</h3>
      <p>${t('Aplikasi memeriksa versi baru dan perbaikan terjemahan di mypresenter.app. Server kami melihat alamat IP komputer Anda, seperti saat Anda membuka situs web.', 'The app checks mypresenter.app for a newer version and for corrected translations. Our server sees the IP address of your computer, as it does when you open a website.')}</p>
      <h3>${t('Akses booth', 'Booth access')}</h3>
      <p>${t('Aplikasi terhubung ke access.mypresenter.app supaya ponsel dan browser dapat menemukan booth Anda. Aplikasi mengirim nama booth, ID, dan kode akses. Nama awalnya adalah nama komputer, dan Anda dapat mengubahnya. Server baru menyimpan data ini setelah perangkat pertama terhubung. Kode akses disimpan sebagai hash.', 'The app connects to access.mypresenter.app, so that phones and browsers can find your booth. It sends the name of the booth, its ID and its passcode. The name is first that of the computer, and you can change it. The server stores this only after the first device connects. It stores the passcode as a hash.')}</p>
      <p>${t('Untuk setiap perangkat yang terhubung, kami mencatat waktu, jenis perangkat, alamat IP, serta perkiraan kota dan negaranya. Operator dapat melihat catatan ini. Kami menghapusnya setelah 30 hari.', 'For each device that connects, we record the time, the type of device, its IP address and its approximate city and country. The operator can see these records. We delete them after 30 days.')}</p>
      <p>${t('Saat operator bekerja di browser, pratinjau layar dan perintahnya melewati server kami.', 'When an operator works in the browser, the previews of the screens and the commands pass through our server.')}</p>
      <p>${t('Untuk menutup akses ini, buka <b>Pengaturan</b>, pilih <b>Akses booth</b>, lalu matikan <b>Izinkan akses jarak jauh</b>. Setelah itu tidak ada ponsel atau browser yang dapat terhubung lewat server kami.', 'To close this access, open <b>Settings</b>, select <b>Booth access</b> and turn off <b>Allow remote access</b>. After that, no phone or browser can connect through our server.')}</p>
      <h3>${t('myPlan dan pembicara', 'myPlan and speakers')}</h3>
      <p>${t(`Jika Anda memakai myPlan atau memberi kode kepada pembicara, rundown, teks lagu, dan berkasnya disalin antara komputer Anda dan server kami. Baca <a href="${plan}privacy.html">kebijakan privasi myPlan</a> dan <a href="${remotePages.id}#privacy">kebijakan privasi myPresenter Remote</a>.`, `If you use myPlan or give a speaker a code, the plans, song texts and files are copied between your computer and our server. Read the <a href="${plan}privacy.html#en">myPlan privacy policy</a> and the <a href="${remotePages.en}#privacy">myPresenter Remote privacy policy</a>.`)}</p>
      <h3>${t('Cadangan cloud', 'Cloud backup')}</h3>
      <p>${t('Jika cadangan cloud disiapkan di komputer Anda, server kami menyimpan salinan terakhir pustaka, pengaturan, dan media dari satu ibadah. Salinan untuk pindah ke komputer lain dihapus setelah 6 jam.', 'If cloud backup is set up on your computer, our server keeps the last copy of the library, the settings and the media of one service. A copy for a move to another computer is deleted after 6 hours.')}</p>
    </section>
    <section id="services">
      <h2>${t('Layanan lain yang Anda pakai', 'Other services that you use')}</h2>
      <p>${t('Aplikasi menghubungi layanan berikut hanya untuk fitur yang Anda pakai. Layanan itu melihat alamat IP Anda dan hal yang Anda minta.', 'The app contacts these services only for the features that you use. They see your IP address and what you ask for.')}</p>
      <ul>
        <li>${t('YouTube, untuk lagu dan video yang Anda tambahkan dari sana.', 'YouTube, for songs and videos that you add from there.')}</li>
        <li>${t('Google dan Canva, untuk presentasi dan berkas yang Anda tautkan.', 'Google and Canva, for presentations and files that you link.')}</li>
        <li>${t('eBible.org, untuk Alkitab yang Anda unduh.', 'eBible.org, for Bibles that you download.')}</li>
        <li>${t('GitHub, untuk font dalam presentasi yang Anda impor dan untuk pembaruan pengunduh YouTube.', 'GitHub, for fonts in presentations that you import and for updates of the YouTube downloader.')}</li>
        <li>${t('Anthropic, hanya jika kunci API Anda sendiri tersimpan di komputer. Layanan ini menerima pertanyaan Anda di <b>Tanya</b>, keterangan tentang apa yang sedang tayang, dan lirik yang diperiksa.', 'Anthropic, only if your own API key is stored on the computer. It receives your questions in <b>Ask</b>, details of what is on air, and the lyrics that are checked.')}</li>
      </ul>
    </section>
    <section id="delete">
      <h2>${t('Menghapus data Anda', 'Delete your data')}</h2>
      <p>${t('Untuk menghapus data di komputer, copot pemasangan myPresenter, lalu hapus folder di atas dan folder cadangan. Lokasi folder cadangan ada di <b>Pengaturan</b>, <b>Cadangan</b>.', 'To delete the data on your computer, uninstall myPresenter and then delete the folder above and the backup folder. <b>Settings</b>, <b>Backups</b> shows where the backup folder is.')}</p>
      <p>${t(`Untuk menghapus data booth di server kami, kirim ID akses booth ke ${contact}. ID itu ada di <b>Pengaturan</b>, <b>Akses booth</b>. Jangan kirim kode aksesnya.`, `To delete the data of your booth on our server, send its access ID to ${contact}. You find the ID in <b>Settings</b>, <b>Booth access</b>. Do not send the passcode.`)}</p>
      <p>${t('Kami tidak menjual data Anda dan tidak memakainya untuk iklan. Pertanyaan tentang privasi dapat dikirim ke alamat yang sama.', 'We do not sell your data or use it for advertising. Send questions about privacy to the same address.')}</p>
    </section>
  </article></div>` })
}
