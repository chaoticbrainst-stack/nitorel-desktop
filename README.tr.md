# Nitorel Desktop

Omarchy için yerel bir çalışma alanı. Tasks, Calendar, Habit, Dump, Daily Note, Obsidian ve Hermes aynı pencereden erişilebilir. Bağlantılar isteğe bağlıdır. Veriler seçilen sağlayıcıda veya Obsidian kasasında kalır.

Bu dal bir geliştirme derlemesidir. Doğrulanan işlevler ve açık kabul kriterleri [doğrulama kaydında](docs/VERIFICATION.md) yer alır.

## Paketi kontrol et

```bash
bash scripts/install.sh --check
python -m unittest discover -s tests
bash tests/smoke_qml.sh
bash tests/smoke_install.sh
```

## Kur veya güncelle

```bash
bash scripts/install.sh
```

Kurucu önceki sürümü yedekler, Omarchy shell’i yeniden başlatır ve yeni sürümü etkinleştirir. Etkinleştirme başarısız olursa önceki dosyaları geri yükler. Kurucunun yazdırdığı komutla Nitorel’i seçilen çalışma alanında açabilirsin. Varsayılan çalışma alanı 9’dur.

Yedekten dönmek için kurucudan aldığın yedek yolunu kullan.

```bash
bash scripts/rollback.sh /mutlak/yol/nitorel-backup.XXXXXXXX
```

İlk kurulumu kaldırmak için `bash scripts/uninstall.sh` komutunu kullan. Kaldırma işlemi eklentiyi ve varsa Nitorel’in otomatik başlatma kaydını yedekler.

[Ürün kapsamı](docs/PRODUCT.md) · [Mimari](docs/ARCHITECTURE.md) · [Nitorel hesap sözleşmesi](docs/MCP-INTEGRATION.md)
