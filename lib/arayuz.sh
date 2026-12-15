#!/bin/bash
# GUI (Zenity) ve TUI (whiptail) arayüzleri
# İki arayüz de aynı fonksiyonları kullanır; KIP değişkeni hangisinin açılacağını belirler.

KIP=""
GECICI=""

# Menüdeki seçenekler (Bash dizisi: numara, açıklama, numara, açıklama, ...)
SECENEKLER=(
    1 "Canlı kaynak raporu oluştur"
    2 "Ölçüm ayarlarını değiştir"
    3 "Örnek raporu aç"
    4 "Günlük rapor zamanla"
    5 "Zamanlanan görevi göster"
    6 "Zamanlanan görevi kaldır"
)

# Ana menüyü gösterir, seçilen numarayı yazar
menu_goster() {
    local bilgi="Hedef: $HEDEF  |  CPU örneği: $MS ms  |  Eşik: %$ESIK"
    if [ "$KIP" = gui ]; then
        zenity --list --title="Sistem Nabzı" --text="$bilgi" \
            --column="No" --column="İşlem" --width=520 --height=360 \
            --ok-label="Aç" --cancel-label="Çık" "${SECENEKLER[@]}"
    else
        # whiptail seçimi stderr'e yazar; 3>&1 1>&2 2>&3 ile stdout'a çeviriyoruz
        whiptail --title "Sistem Nabzı" --ok-button "Aç" --cancel-button "Çık" \
            --menu "$bilgi" 18 76 6 "${SECENEKLER[@]}" 3>&1 1>&2 2>&3
    fi
}

# Bilgi mesajı gösterir
mesaj_goster() {
    if [ "$KIP" = gui ]; then
        zenity --info --title="Sistem Nabzı" --width=500 --no-markup --text="$1"
    else
        whiptail --title "Sistem Nabzı" --msgbox "$1" 14 78
    fi
}

# Kullanıcıdan metin alır. $1: soru, $2: varsayılan değer
giris_al() {
    if [ "$KIP" = gui ]; then
        zenity --entry --title="Sistem Nabzı" --width=480 --text="$1" --entry-text="$2"
    else
        whiptail --title "Sistem Nabzı" --inputbox "$1" 10 76 "$2" 3>&1 1>&2 2>&3
    fi
}

# Evet/Hayır sorusu sorar. Evet ise 0 döner
onay_al() {
    if [ "$KIP" = gui ]; then
        zenity --question --title="Sistem Nabzı" --width=460 --no-markup --text="$1" \
            --ok-label="Evet" --cancel-label="Hayır"
    else
        whiptail --title "Sistem Nabzı" --yes-button "Evet" --no-button "Hayır" --yesno "$1" 10 76
    fi
}

# Raporu üretir, gösterir ve istenirse dosyaya kaydeder. $1: rapor veya ornek
rapor_menusu() {
    local dosya klasor
    if ! rapor_uret "$1" > "$GECICI" 2> "$GECICI.hata"; then
        mesaj_goster "$(cat "$GECICI.hata")"
        return
    fi

    if [ "$KIP" = gui ]; then
        # Zenity'de "Kaydet" düğmesine basılırsa devam edilir
        zenity --text-info --title="Sistem Nabzı | Kaynak raporu" --filename="$GECICI" \
            --font="Monospace 11" --width=760 --height=620 \
            --ok-label="Kaydet" --cancel-label="Kapat" || return
        dosya=$(zenity --file-selection --save --title="Raporu kaydet" \
            --filename="$HOME/rapor-nabiz.txt") || return
    else
        whiptail --title "Sistem Nabzı | Kaynak raporu" --scrolltext --ok-button "Devam" \
            --textbox "$GECICI" 24 80
        onay_al "Raporu dosyaya kaydetmek ister misiniz?" || return
        dosya=$(giris_al "Raporun kaydedileceği dosya" "$HOME/rapor-nabiz.txt") || return
    fi

    klasor=$(dirname "$dosya")
    if [ ! -w "$klasor" ]; then
        hata "Bu klasöre yazma izni yok: $klasor"
        mesaj_goster "Bu klasöre yazma izni yok: $klasor"
        return
    fi
    cp "$GECICI" "$dosya"
    islem_yaz "Rapor kaydedildi: $dosya"
    mesaj_goster "Rapor kaydedildi: $dosya"
}

# Hedef dizin, ölçüm süresi ve eşiği değiştirir
ayar_menusu() {
    local eski_hedef=$HEDEF eski_ms=$MS eski_esik=$ESIK
    HEDEF=$(giris_al "Ölçülecek dizin" "$HEDEF") || { HEDEF=$eski_hedef; return; }
    MS=$(giris_al "CPU örnek süresi (100-5000 ms)" "$MS") || { MS=$eski_ms; return; }
    ESIK=$(giris_al "Uyarı eşiği (1-100)" "$ESIK") || { ESIK=$eski_esik; return; }

    # Geçersiz değer girildiyse eski ayarlara dön
    if ! ayar_kontrol 2> "$GECICI.hata"; then
        HEDEF=$eski_hedef
        MS=$eski_ms
        ESIK=$eski_esik
        mesaj_goster "$(cat "$GECICI.hata")"
    fi
}

# Günlük rapor için cron görevi ekler
cron_menusu() {
    local saat
    saat=$(giris_al "Günlük raporun saati (SS:DD)" "08:00") || return
    mesaj_goster "$(cron_ekle "$saat" "" 2>&1)"
}

# Arayüzü başlatır. $1: gui veya tui
arayuz() {
    local secim
    KIP=$1

    if [ "$KIP" = gui ]; then
        bagimlilik_kontrol zenity || return 1
        if [ -z "$DISPLAY" ] && [ -z "$WAYLAND_DISPLAY" ]; then
            hata "GUI için grafik oturumu gerekli."
            return 1
        fi
    else
        bagimlilik_kontrol whiptail || return 1
        if [ ! -t 0 ]; then
            hata "TUI için bir terminal penceresi gerekli."
            return 1
        fi
    fi

    # Rapor önizlemesi için geçici dosya; program bitince silinir
    GECICI=$(mktemp)
    trap 'rm -f "$GECICI" "$GECICI.hata"' EXIT

    # Kullanıcı "Çık" diyene kadar menüyü tekrar göster
    while secim=$(menu_goster); do
        case $secim in
            1) rapor_menusu rapor ;;
            2) ayar_menusu ;;
            3) rapor_menusu ornek ;;
            4) cron_menusu ;;
            5) mesaj_goster "$(cron_durum 2>&1)" ;;
            6)
                if onay_al "Zamanlanan Sistem Nabzı görevi kaldırılsın mı?"; then
                    mesaj_goster "$(cron_kaldir 2>&1)"
                fi
                ;;
        esac
    done
}
