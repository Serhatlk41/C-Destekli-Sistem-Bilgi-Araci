#!/bin/bash
# Rapor üretme fonksiyonları

# Eşik, ölçüm süresi ve hedef dizini kontrol eder
ayar_kontrol() {
    if ! [[ $ESIK =~ ^[0-9]+$ ]] || [ "$ESIK" -lt 1 ] || [ "$ESIK" -gt 100 ]; then
        hata "Uyarı eşiği 1-100 arasında bir sayı olmalıdır: $ESIK"
        return 1
    fi
    if ! [[ $MS =~ ^[0-9]+$ ]] || [ "$MS" -lt 100 ] || [ "$MS" -gt 5000 ]; then
        hata "Örnek süresi 100-5000 milisaniye olmalıdır: $MS"
        return 1
    fi
    if [ ! -d "$HEDEF" ]; then
        hata "Hedef dizin bulunamadı: $HEDEF"
        return 1
    fi
    if [ ! -r "$HEDEF" ] || [ ! -x "$HEDEF" ]; then
        hata "Hedef dizine erişim izni yok: $HEDEF"
        return 1
    fi
}

# Ham ölçüm verisini verir: örnek dosyadan ya da C programından
olcum_al() {
    if [ "$1" = ornek ]; then
        cat "$ORNEK"
    else
        if [ ! -x "$OLCUM" ]; then
            hata "C programı bulunamadı. Proje klasöründe make komutunu çalıştırın."
            return 1
        fi
        # C programının hata mesajları da günlüğe gider
        "$OLCUM" "$HEDEF" "$MS" 2>> "$GUNLUK"
    fi
}

# Ham veriden tek bir alanın değerini okur. Örnek: deger_oku "$ham" ram_toplam_kib
deger_oku() {
    echo "$1" | grep "^$2=" | cut -d= -f2
}

# Rapor tablosunu yazar
# Pipe: gawk yüzdeleri hesaplar -> sort en doludan sıralar -> gawk tabloyu çizer
tablo_yaz() {
    echo "$1" |
        LC_ALL=C gawk -F= -f "$KOK/lib/metrikler.awk" |
        LC_ALL=C sort -t "$(printf '\t')" -k1,1nr |
        gawk -F '\t' -v esik="$ESIK" '
            BEGIN {
                printf "%-7s %8s  %-12s  %s\n", "KAYNAK", "KULLANIM", "DOLULUK", "DURUM"
                print "---------------------------------------------------"
            }
            {
                if ($1 < 0) {
                    yuzde = "-"; durum = "Ölçüm yok"; dolu = 0
                } else {
                    yuzde = $1 "%"; dolu = int($1 / 10)
                    if ($1 >= esik) { durum = "UYARI"; uyari++ } else durum = "Normal"
                }
                cubuk = ""
                for (i = 1; i <= 10; i++) cubuk = cubuk (i <= dolu ? "#" : "-")
                printf "%-7s %8s  [%s]  %s\n    %s\n", $2, yuzde, cubuk, durum, $3
            }
            END { printf "\nEşiğe ulaşan kaynak sayısı  %d\n", uyari }'
}

# Raporu ekrana yazar. $1: "rapor" (canlı) veya "ornek"
rapor_uret() {
    local tur=$1
    local ham alan_sayisi saniye
    ayar_kontrol || return 1
    ham=$(olcum_al "$tur") || { hata "Ölçüm alınamadı."; return 1; }

    # Düzenli ifade: her satır "kucuk_harfli_ad=sayi" biçiminde olmalı, toplam 15 alan
    alan_sayisi=$(echo "$ham" | grep -cE '^[[:lower:]_]+=[0-9]+$')
    if [ "$alan_sayisi" -ne 15 ]; then
        hata "Ölçüm verisi eksik veya bozuk ($alan_sayisi/15 alan)."
        return 1
    fi

    saniye=$(deger_oku "$ham" calisma_saniye)
    echo "SİSTEM NABZI | Kaynak raporu"
    echo "==============================================="
    if [ "$tur" = ornek ]; then
        echo "Kaynak        Örnek veri"
    else
        echo "Kaynak        Canlı ölçüm"
        echo "Ölçüm zamanı  $(date '+%F %T')"
        echo "Hedef dizin   $HEDEF"
    fi
    echo "CPU örneği    $MS ms"
    echo "Uyarı eşiği   $ESIK%"
    echo "Sistem        $(deger_oku "$ham" cpu_mantiksal) mantıksal CPU · $((saniye / 86400)) gün $((saniye / 3600 % 24)) saat"
    echo
    tablo_yaz "$ham"
    islem_yaz "Rapor üretildi. Tür: $tur, hedef: $HEDEF, eşik: $ESIK%"
}

# Raporu dosyaya kaydeder. $1: rapor türü, $2: dosya yolu
rapor_kaydet() {
    local tur=$1
    local dosya=$2
    local klasor rapor
    klasor=$(dirname "$dosya")
    if [ ! -d "$klasor" ] || [ ! -w "$klasor" ]; then
        hata "Rapor klasörü yok veya yazma izni yok: $klasor"
        return 1
    fi
    if [ "$dosya" -ef "$GUNLUK" ]; then
        hata "Rapor, işlem günlüğünün üzerine yazılamaz."
        return 1
    fi
    rapor=$(rapor_uret "$tur") || return 1
    echo "$rapor" > "$dosya"
    islem_yaz "Rapor kaydedildi: $dosya"
    echo "Rapor yazıldı: $dosya"
}
