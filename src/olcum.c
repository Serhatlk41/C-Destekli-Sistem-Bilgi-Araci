#define _POSIX_C_SOURCE 200809L

#include <errno.h>
#include <inttypes.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/statvfs.h>
#include <sys/sysinfo.h>
#include <time.h>
#include <unistd.h>

enum {
    CPU_BOSTA = 3,
    CPU_IOWAIT = 4,
    CPU_ALAN_SAYISI = 8
};

struct bellek {
    uint64_t ram_toplam;
    uint64_t ram_kullanilabilir;
    uint64_t swap_toplam;
    uint64_t swap_bos;
};

static bool cpu_oku(uint64_t sayac[CPU_ALAN_SAYISI])
{
    FILE *dosya = fopen("/proc/stat", "r");
    if (dosya == NULL) {
        perror("/proc/stat");
        return false;
    }

    char satir[256];
    bool okundu = fgets(satir, sizeof satir, dosya) != NULL;
    fclose(dosya);
    if (!okundu ||
        sscanf(satir, "cpu %" SCNu64 " %" SCNu64 " %" SCNu64 " %" SCNu64
                      " %" SCNu64 " %" SCNu64 " %" SCNu64 " %" SCNu64,
               &sayac[0], &sayac[1], &sayac[2], &sayac[3],
               &sayac[4], &sayac[5], &sayac[6], &sayac[7]) != CPU_ALAN_SAYISI) {
        fputs("/proc/stat: toplam CPU sayaçları okunamadı.\n", stderr);
        return false;
    }
    return true;
}

static bool cpu_ornekle(long ms, uint64_t *toplam, uint64_t *bosta)
{
    uint64_t ilk[CPU_ALAN_SAYISI], son[CPU_ALAN_SAYISI];
    if (!cpu_oku(ilk)) {
        return false;
    }

    struct timespec bekleme = {ms / 1000, (ms % 1000) * 1000000L};
    while (nanosleep(&bekleme, &bekleme) == -1) {
        if (errno != EINTR) {
            perror("nanosleep");
            return false;
        }
    }
    if (!cpu_oku(son)) {
        return false;
    }

    *toplam = 0;
    *bosta = 0;
    for (size_t i = 0; i < CPU_ALAN_SAYISI; i++) {
        if (son[i] < ilk[i]) {
            /* Linux, iowait sayacının bazı durumlarda azalmasına izin verir. */
            if (i == CPU_IOWAIT) {
                continue;
            }
            fputs("CPU sayacı geriledi. Ölçümü yeniden çalıştırın.\n", stderr);
            return false;
        }
        uint64_t fark = son[i] - ilk[i];
        *toplam += fark;
        if (i == CPU_BOSTA || i == CPU_IOWAIT) {
            *bosta += fark;
        }
    }
    if (*toplam == 0) {
        fputs("CPU sayacı ilerlemedi. Örnek süresini artırın.\n", stderr);
        return false;
    }
    return true;
}

static bool bellek_oku(struct bellek *bellek)
{
    struct {
        const char *ad;
        uint64_t *hedef;
        bool okundu;
    } alanlar[] = {
        {"MemTotal", &bellek->ram_toplam, false},
        {"MemAvailable", &bellek->ram_kullanilabilir, false},
        {"SwapTotal", &bellek->swap_toplam, false},
        {"SwapFree", &bellek->swap_bos, false}
    };

    FILE *dosya = fopen("/proc/meminfo", "r");
    if (dosya == NULL) {
        perror("/proc/meminfo");
        return false;
    }
    char satir[256], ad[32], birim[8];
    uint64_t deger;
    while (fgets(satir, sizeof satir, dosya) != NULL) {
        if (sscanf(satir, "%31[^:]: %" SCNu64 " %7s", ad, &deger, birim) != 3 ||
            strcmp(birim, "kB") != 0) {
            continue;
        }
        for (size_t i = 0; i < sizeof alanlar / sizeof alanlar[0]; i++) {
            if (strcmp(ad, alanlar[i].ad) == 0) {
                *alanlar[i].hedef = deger;
                alanlar[i].okundu = true;
                break;
            }
        }
    }
    bool hata = ferror(dosya);
    fclose(dosya);
    if (hata) {
        fputs("/proc/meminfo okunamadı.\n", stderr);
        return false;
    }
    for (size_t i = 0; i < sizeof alanlar / sizeof alanlar[0]; i++) {
        if (!alanlar[i].okundu) {
            fprintf(stderr, "/proc/meminfo: %s alanı bulunamadı.\n", alanlar[i].ad);
            return false;
        }
    }
    if (bellek->ram_toplam == 0 || bellek->ram_kullanilabilir > bellek->ram_toplam ||
        bellek->swap_bos > bellek->swap_toplam) {
        fputs("/proc/meminfo: bellek sayaçları tutarsız.\n", stderr);
        return false;
    }
    return true;
}

static bool disk_oku(const char *hedef, struct statvfs *disk)
{
    struct stat dosya;
    if (stat(hedef, &dosya) == -1) {
        perror(hedef);
        return false;
    }
    if (!S_ISDIR(dosya.st_mode)) {
        fprintf(stderr, "Hedef bir dizin olmalıdır: %s\n", hedef);
        return false;
    }
    if (statvfs(hedef, disk) == -1) {
        perror("statvfs");
        return false;
    }
    if (disk->f_frsize == 0 || disk->f_blocks == (fsblkcnt_t)-1 ||
        disk->f_bfree > disk->f_blocks || disk->f_bavail > disk->f_bfree) {
        fputs("Dosya sistemi geçerli blok sayaçları bildirmedi.\n", stderr);
        return false;
    }
    /* Inode kapasitesi bildirmeyen dosya sistemlerinde iki alan da sıfırlanır. */
    if (disk->f_files == (fsfilcnt_t)-1 || disk->f_ffree > disk->f_files) {
        disk->f_files = 0;
        disk->f_ffree = 0;
    }
    return true;
}

int main(int argc, char **argv)
{
    if (argc != 3) {
        fputs("Kullanım: nabiz-olcum DİZİN ÖRNEK_MS\n", stderr);
        return EXIT_FAILURE;
    }
    errno = 0;
    char *son;
    long ms = strtol(argv[2], &son, 10);
    if (errno != 0 || *son != '\0' || strspn(argv[2], "0123456789") != strlen(argv[2]) ||
        ms < 100 || ms > 5000) {
        fputs("Örnek süresi 100–5000 milisaniye olmalıdır.\n", stderr);
        return EXIT_FAILURE;
    }

    struct statvfs disk;
    struct bellek bellek;
    struct sysinfo sistem;
    uint64_t cpu_toplam, cpu_bosta;
    if (!disk_oku(argv[1], &disk) || !cpu_ornekle(ms, &cpu_toplam, &cpu_bosta) ||
        !bellek_oku(&bellek)) {
        return EXIT_FAILURE;
    }
    if (sysinfo(&sistem) == -1) {
        perror("sysinfo");
        return EXIT_FAILURE;
    }
    long mantiksal_cpu = sysconf(_SC_NPROCESSORS_ONLN);
    if (mantiksal_cpu < 1 || sistem.uptime < 0) {
        fputs("Sistem çalışma süresi veya mantıksal CPU sayısı okunamadı.\n", stderr);
        return EXIT_FAILURE;
    }

    printf(
        "surum=1\ncpu_mantiksal=%ld\ncalisma_saniye=%ld\n"
        "cpu_toplam_tick=%" PRIu64 "\ncpu_bosta_tick=%" PRIu64 "\n"
        "ram_toplam_kib=%" PRIu64 "\nram_kullanilabilir_kib=%" PRIu64 "\n"
        "swap_toplam_kib=%" PRIu64 "\nswap_bos_kib=%" PRIu64 "\n"
        "disk_blok_bayt=%ju\ndisk_toplam_blok=%ju\ndisk_bos_blok=%ju\n"
        "disk_kullanici_bos_blok=%ju\ninode_toplam=%ju\ninode_bos=%ju\n",
        mantiksal_cpu, sistem.uptime, cpu_toplam, cpu_bosta,
        bellek.ram_toplam, bellek.ram_kullanilabilir, bellek.swap_toplam, bellek.swap_bos,
        (uintmax_t)disk.f_frsize, (uintmax_t)disk.f_blocks, (uintmax_t)disk.f_bfree,
        (uintmax_t)disk.f_bavail, (uintmax_t)disk.f_files, (uintmax_t)disk.f_ffree);
    if (fflush(stdout) == EOF) {
        perror("Ölçüm çıktısı");
        return EXIT_FAILURE;
    }
    return EXIT_SUCCESS;
}
