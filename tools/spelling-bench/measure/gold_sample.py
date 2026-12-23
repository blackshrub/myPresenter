# My hand labels for the 300-element sample (sample_view.txt): (element n, wrong, right, category).
# Whitespace and apostrophe-character variants are counted separately by script, not listed here.
GOLD = [
 (10,'milikMu','milik-Mu','god'),(32,'JanjiMu','Janji-Mu','god'),(52,'anakMu','anak-Mu','god'),(52,'denganMu','dengan-Mu','god'),
 (58,'rencanaMu','rencana-Mu','god'),(62,'memujiMu','memuji-Mu','god'),(80,'tahtaMu','takhta-Mu','god'),(80,'mahkotaNya','mahkota-Nya','god'),
 (86,'KasihMu','Kasih-Mu','god'),(92,'menyembahMu','menyembah-Mu','god'),(118,'kemuliaanMu','kemuliaan-Mu','god'),(118,'suciMu','suci-Mu','god'),
 (129,'melepaskanMu','melepaskan-Mu','god'),(136,'kasihMu','kasih-Mu','god'),(163,'KasihMu','Kasih-Mu','god'),(163,'korbanMu','korban-Mu','god'),
 (177,'menyembahMu','menyembah-Mu','god'),(207,'FirmanMu','Firman-Mu','god'),(207,'padaMu','pada-Mu','god'),(254,'mengasihiMu','mengasihi-Mu','god'),
 (12,'kepada-MU','kepada-Mu','god'),(111,'memanggil-mu','memanggil-Mu','god'),
 (199,'dimana','di mana','di'),(254,'disini','di sini','di'),(278,'dihadapan','di hadapan','di'),(126,'Kemanapun','Ke mana pun','di'),
 (26,'slalu',"s'lalu",'elision'),(70,'tlah',"t'lah",'elision'),(70,'diprintahkan',"dip'rintahkan",'elision'),(85,'kutrima',"kut'rima",'elision'),
 (179,'‘tak','tak','elision'),
 (35,'tahta-Mu','takhta-Mu','kbbi'),(89,'BERTAHTA','BERTAKHTA','kbbi'),(217,'DIPERSILAHKAN','DIPERSILAKAN','kbbi'),(282,'Mempraktekkan','Mempraktikkan','kbbi'),
 (265,'besinar','bersinar','typo'),(107,'yg','yang','typo'),(76,'excelcis','excelsis','typo'),
 (107,'CARA','cara','caps'),(94,'kau','Kau','caps'),(202,'tb','TB','caps'),(209,'yesaya','Yesaya','caps'),(209,'tb','TB','caps'),(223,'tb','TB','caps'),
 (191,'tri tunggal','Tritunggal','caps'),(18,'Maha tinggi','Mahatinggi','caps'),
 (105,'Hutang ku','Hutangku','pronoun'),
 (275,'5.Memberikan','5. Memberikan','punct'),(282,'4.Mempraktekkan','4. Mempraktikkan','punct'),
]
# Held, not counted as errors for precision: "kan" for 'kan (#65, #102 x2, #151), TB house spellings
# (nafas #91, kuatir #123, hutang #105, goncang #179, kekuatiran #185).
