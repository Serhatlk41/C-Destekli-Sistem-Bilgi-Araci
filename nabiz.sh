#!/bin/bash
# Sistem Nabzı - C destekli sistem bilgi aracı (Modül 3.8)
# CPU, RAM, takas, disk ve inode kullanımını raporlar.
# Kullanım: bash nabiz.sh --yardim

# Proje klasörü ve dosya yolları
KOK=$(cd "$(dirname "$0")" && pwd)
OLCUM="$KOK/build/nabiz-olcum"
ORNEK="$KOK/ornekler/olcum.txt"

# Ayarlar: ortam değişkeni tanımlıysa onu, değilse varsayılanı kullan
HEDEF=${NABIZ_HEDEF:-/}
ESIK=${NABIZ_ESIK:-80}
MS=${NABIZ_ORNEK_MS:-500}
DURUM=${NABIZ_DURUM:-$HOME/.local/state/sistem-nabzi}
GUNLUK="$DURUM/islemler.log"

# Diğer dosyalardaki fonksiyonları yükle
source "$KOK/lib/rapor.sh"
source "$KOK/lib/cron.sh"
source "$KOK/lib/arayuz.sh"

kullanim() {
    echo "Sistem Nabzı | C destekli Pardus kaynak raporu"
    echo
    echo "  bash nabiz.sh --cli rapor [--hedef DİZİN] [--ornek-ms MS] [--esik YÜZDE] [--cikti DOSYA]"
    echo "  bash nabiz.sh --cli ornek [--esik YÜZDE] [--cikti DOSYA]"
    echo "  bash nabiz.sh --cli cron-ekle [--saat SS:DD] [--hedef DİZİN] [--cikti DOSYA]"
    echo "  bash nabiz.sh --cli cron-durum"
    echo "  bash nabiz.sh --cli cron-kaldir"
    echo "  bash nabiz.sh --gui"
    echo "  bash nabiz.sh --tui"
    echo
    echo "Canlı rapordan önce C programını make ile derleyin."
    echo "Varsayılan hedef /, CPU örnek süresi 500 ms, uyarı eşiği %80."
}

# Günlüğe tarihli bilgi satırı ekler (>> ile dosyanın sonuna yazar)
islem_yaz() {
    echo "$(date '+%F %T') [BİLGİ] $*" >> "$GUNLUK"
}

# Hata mesajını ekrana yazar, aynı mesajı 2>> ile günlüğe de ekler
hata() {
    echo "Hata: $*" >&2
    { echo "$(date '+%F %T') [HATA] $*" >&2; } 2>> "$GUNLUK"
    return 1
}

# Verilen komutların sistemde kurulu olup olmadığını kontrol eder
bagimlilik_kontrol() {
    local eksik=()
    local komut
    for komut in "$@"; do
        if ! command -v "$komut" > /dev/null; then
            eksik+=("$komut")
        fi
    done
    if [ ${#eksik[@]} -gt 0 ]; then
        hata "Eksik paket: ${eksik[*]}. Kurulum için README dosyasına bakın."
        return 1
    fi
}

# Durum klasörünü ve işlem günlüğünü hazırlar
gunluk_hazirla() {
    if ! mkdir -p "$DURUM" || ! touch "$GUNLUK"; then
        echo "Hata: İşlem günlüğü açılamadı: $GUNLUK" >&2
        return 1
    fi
}

# --cli komutlarını çalıştırır
cli() {
    local komut=$1
    local cikti=""
    local saat="08:00"
    shift

    # Seçenekleri sırayla oku
    while [ $# -gt 0 ]; do
        if [ $# -lt 2 ]; then
            hata "Seçeneğin değeri eksik: $1"
            return 1
        fi
        case $1 in
            --hedef)    HEDEF=$2 ;;
            --ornek-ms) MS=$2 ;;
            --esik)     ESIK=$2 ;;
            --cikti)    cikti=$2 ;;
            --saat)     saat=$2 ;;
            *) hata "Geçersiz seçenek: $1"; return 1 ;;
        esac
        shift 2
    done

    case $komut in
        rapor|ornek)
            if [ -z "$cikti" ]; then
                rapor_uret "$komut"
            else
                rapor_kaydet "$komut" "$cikti"
            fi
            ;;
        cron-ekle)   cron_ekle "$saat" "$cikti" ;;
        cron-durum)  cron_durum ;;
        cron-kaldir) cron_kaldir ;;
        *)
            hata "Bilinmeyen komut: $komut"
            kullanim >&2
            return 1
            ;;
    esac
}

# Ana program: hangi kipte çalışılacağını seçer
gunluk_hazirla || exit 1
bagimlilik_kontrol gawk sort grep date || exit 1

case $1 in
    --cli) shift; cli "$@" ;;
    --gui) arayuz gui ;;
    --tui) arayuz tui ;;
    ""|--yardim|-h) kullanim ;;
    *)
        hata "Geçersiz kip: $1"
        kullanim >&2
        exit 1
        ;;
esac
