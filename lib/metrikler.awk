function boyut(bayt,    birim, i) {
    split("B KiB MiB GiB TiB PiB EiB", birim, " ")
    for (i = 1; bayt >= 1024 && i < 7; i++) bayt /= 1024
    return sprintf(i == 1 ? "%.0f %s" : "%.1f %s", bayt, birim[i])
}

function metrik(ad, dolu, toplam, aciklama) {
    printf "%d\t%s\t%s\n", (toplam > 0 ? int(dolu * 100 / toplam) : -1), ad, aciklama
}

{ sayac[$1] = $2 + 0 }

END {
    cpu = sayac["cpu_toplam_tick"]
    bosta = sayac["cpu_bosta_tick"]
    ram = sayac["ram_toplam_kib"] * 1024
    ram_musait = sayac["ram_kullanilabilir_kib"] * 1024
    takas = sayac["swap_toplam_kib"] * 1024
    takas_bos = sayac["swap_bos_kib"] * 1024

    blok = sayac["disk_blok_bayt"]
    disk = sayac["disk_toplam_blok"] * blok
    disk_bos = sayac["disk_bos_blok"] * blok
    disk_musait = sayac["disk_kullanici_bos_blok"] * blok
    disk_dolu = disk - disk_bos
    inode = sayac["inode_toplam"]
    inode_bos = sayac["inode_bos"]

    if (cpu < 1 || bosta > cpu || ram < 1 || ram_musait > ram || takas_bos > takas ||
        blok < 1 || disk_musait > disk_bos || disk_bos > disk || inode_bos > inode) {
        print "Sayaçlar tutarsız." > "/dev/stderr"
        exit 2
    }

    metrik("CPU", cpu-bosta, cpu, sprintf("%.0f / %.0f sayaç adımı etkin", cpu-bosta, cpu))
    metrik("RAM", ram-ram_musait, ram, boyut(ram-ram_musait) " / " boyut(ram) " · kullanılabilir " boyut(ram_musait))
    metrik("Takas", takas-takas_bos, takas, takas > 0 ?
           boyut(takas-takas_bos) " / " boyut(takas) " · boş " boyut(takas_bos) : "Takas alanı ayrılmamış.")

    # df gibi, normal kullanıcının kullanamadığı ayrılmış blokları paydadan çıkar.
    metrik("Disk", disk_dolu, disk_dolu+disk_musait, disk > 0 ?
           boyut(disk_dolu) " / " boyut(disk) " · kullanılabilir " boyut(disk_musait) : "Blok kapasitesi bildirilmedi.")
    metrik("Inode", inode-inode_bos, inode, inode > 0 ?
           sprintf("%.0f / %.0f inode kullanılıyor", inode-inode_bos, inode) : "Inode kapasitesi bildirilmedi.")
}
