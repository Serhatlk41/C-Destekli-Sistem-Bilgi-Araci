#!/bin/bash
# Günlük rapor için cron görevi ekleme, gösterme ve kaldırma

# Bu etiket, crontab içinde bizim görevimizi diğerlerinden ayırır
CRON_ETIKET="# sistem-nabzi"

# Her gün belirtilen saatte rapor üreten görevi ekler
# $1: saat (SS:DD), $2: rapor dosyası (boşsa varsayılan)
cron_ekle() {
    local saat=$1
    local cikti=$2
    local s d gorev diger
    bagimlilik_kontrol crontab || return 1

    # Düzenli ifade: 00:00 - 23:59 arası saat
    if ! [[ $saat =~ ^([01][0-9]|2[0-3]):[0-5][0-9]$ ]]; then
        hata "Saat SS:DD biçiminde olmalıdır (ör. 08:00): $saat"
        return 1
    fi
    ayar_kontrol || return 1
    if [ ! -x "$OLCUM" ]; then
        hata "C programı bulunamadı. Önce make komutunu çalıştırın."
        return 1
    fi

    # Çıktı verilmediyse ortam değişkenini ya da varsayılanı kullan
    if [ -z "$cikti" ]; then
        cikti=${NABIZ_CRON_CIKTI:-$DURUM/otomatik-rapor.txt}
    fi
    if [[ $cikti == *%* || $KOK == *%* ]]; then
        hata "Cron için dosya yollarında % işareti kullanılamaz."
        return 1
    fi

    # "08:05" -> saat 8, dakika 5 (10# başındaki sıfırı yok sayar)
    s=$((10#${saat%:*}))
    d=$((10#${saat#*:}))
    gorev="$d $s * * * /bin/bash \"$KOK/nabiz.sh\" --cli rapor --hedef \"$HEDEF\" --ornek-ms $MS --esik $ESIK --cikti \"$cikti\" > /dev/null $CRON_ETIKET"

    # Mevcut görevlerden bizimkini çıkar, diğerlerini sakla
    diger=$(crontab -l 2> /dev/null | grep -vF "$CRON_ETIKET")
    # Diğer görevleri ve yeni görevi birlikte crontab'a yükle
    if [ -n "$diger" ]; then
        printf '%s\n%s\n' "$diger" "$gorev" | crontab -
    else
        echo "$gorev" | crontab -
    fi

    islem_yaz "Cron görevi eklendi: her gün $saat"
    echo "Günlük rapor saati  $saat"
    echo "Çıktı dosyası       $cikti"
}

# Mevcut Sistem Nabzı görevini gösterir
cron_durum() {
    bagimlilik_kontrol crontab || return 1
    if ! crontab -l 2> /dev/null | grep -F "$CRON_ETIKET"; then
        echo "Sistem Nabzı için zamanlanmış görev yok."
    fi
}

# Sistem Nabzı görevini siler, diğer görevlere dokunmaz
cron_kaldir() {
    bagimlilik_kontrol crontab || return 1
    if ! crontab -l 2> /dev/null | grep -qF "$CRON_ETIKET"; then
        echo "Kaldırılacak Sistem Nabzı görevi yok."
        return 0
    fi
    local diger
    diger=$(crontab -l | grep -vF "$CRON_ETIKET")
    echo "$diger" | crontab -
    islem_yaz "Cron görevi kaldırıldı"
    echo "Sistem Nabzı görevi kaldırıldı."
}
