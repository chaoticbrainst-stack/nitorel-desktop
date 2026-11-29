# Nitorel Desktop

[Omarchy](https://omarchy.org) için klavye odaklı Nitorel çalışma alanı. TickTick görevleri, takvimleriniz, Nitorel Planner, alışkanlıklar, hızlı not alma, Marks yer imleri ve günlük not kendi çalışma alanındaki tek bir döşeli pencerede bir arada. Omarchy çubuğu, teması ve çalışma alanı geçişleri olduğu gibi kalır.

Her modül isteğe bağlıdır. Yalnızca kullandıklarınızı bağlayın. Bağlı olmayan modüllerde, ilgili ayar sayfasını açan bir **Kur** butonu görünür. Verileriniz sahibi olan hizmette ya da kasada kalır. Nitorel Desktop yalnızca yerel tercihleri ve kaydedilmemiş taslakları tutar.

| Modül | Bağlandığı yer |
| --- | --- |
| Görevler | TickTick CLI üzerinden TickTick |
| Takvim | Google Takvim ve iCloud Takvim (CalDAV). Tarihli görevler ayrı bir katman olarak gösterilir |
| Planner | [Nitorel Planner](https://day.nitorel.com): önümüzdeki yedi gün |
| Habit | Nitorel Habit işaretleme |
| Dump | Nitorel Dump listelerine hızlı not |
| Marks | [Nitorel Marks](https://marks.nitorel.com) gelen kutusu, sonra oku, favoriler ve koleksiyonlar; tek adımda link ekleme |
| Günlük not | Her gün için bir not, Marks gelen kutunuza kaydedilir |

Planner, Habit, Dump, Marks ve günlük not tek bir [Nitorel](https://nitorel.com) hesabıyla çalışır.

Arayüz, Omarchy'de **Kurulum › Dil** altında seçilen dili anında izler. İngilizce ve Türkçe dahildir. Diğer diller İngilizceye döner ve `i18n/` klasörüne her dil için bir JSON dosyası eklenerek çevrilebilir.

## Kurulum

```bash
omarchy plugin add https://github.com/chaoticbrainst-stack/nitorel-desktop.git --enable
```

Omarchy bir güven onayı ister, eklentiyi doğrular ve etkinleştirir. Daha sonra `omarchy plugin update com.nitorel.desktop` ile güncelleyebilirsiniz.

## Açma

- **Bar butonu:** Etkinleştirdikten sonra Nitorel Desktop widget'ını bara ekleyin, Omarchy nereye yerleştireceğinizi sorar. Tıklayınca çalışma alanı açılır ve oraya geçilir. Sağ tıklayınca pencere gösterilir ya da gizlenir.
- **Klavye:** Bu komutu Hyprland kısayollarınızda bir tuşa atayın. Ayarlar › Çalışma alanı sisteminizdeki tam yolu gösterir.

  ```bash
  bash ~/.config/omarchy/plugins/com.nitorel.desktop/scripts/workspace.sh --focus
  ```

Pencere varsayılan olarak 9 numaralı çalışma alanında döşeli açılır. Ayarlar › Çalışma alanı numarayı değiştirir ve oturum açılınca başlatmayı açabilir.

Çalışma alanı içinde: `Ctrl+K` komut paleti (değiştirilebilir), `Ctrl+Shift+N` Dump'a hızlı not, `Ctrl+Shift+F` Marks'ta arama, `Escape` tüm panellere dönüş, `Ctrl+Enter` notu kaydeder ya da mesajı gönderir, `Ctrl+S` günlük notu kaydeder. Dump'ta `Alt+1…9` liste seçer.

## Sağlayıcıları bağlama

**Ayarlar**'ı ya da bir paneldeki **Kur** butonunu açın. İlk açılışta kısa bir kurulum aynı sayfalarda yol gösterir.

- **TickTick**, bu bilgisayarda oturum açılmış TickTick CLI'ı kullanır.
- **Google Takvim** için bir Google OAuth *Desktop* istemci JSON'u gerekir, oturum tarayıcıda açılır. **iCloud Takvim**, Apple hesabı e-postanızı ve [uygulamaya özel bir parolayı](https://support.apple.com/tr-tr/102654) kullanır. Python `icalendar` modülü gerekir.
- **Nitorel** oturumu tarayıcıda açılır. Habit işaretleme, Dump'a not ekleme ve Marks (günlük not dahil) ayrı izin ister.

Token'lar ve parolalar Linux anahtarlığında (Secret Service) saklanır. Ağ erişimi yalnızca bağladığınız sağlayıcılara, zaman aşımı ve yanıt boyutu sınırlarıyla yapılır.

## Gereksinimler

Shell eklentileriyle (Quickshell) birlikte Omarchy, Python 3, kayıtlı kimlik bilgileri için `secret-tool`, çalışma alanı komutu için `hyprctl` ve `jq`. Sağlayıcıya özel araçlar yalnızca o sağlayıcıyı seçerseniz gerekir.

## Kaldırma

```bash
omarchy plugin remove com.nitorel.desktop
```

Sağlayıcı hesapları ve `~/.config/nitorel-desktop*` altındaki yerel tercih dosyaları yerinde kalır. Artık gerekmiyorsa silebilirsiniz. Kayıtlı kimlik bilgilerini eklentiyi kaldırmadan önce Ayarlar'dan silebilirsiniz.

## Geliştirme

```bash
bash scripts/install.sh --check   # manifesti ve Python kaynaklarını doğrular
python -m unittest discover -s tests
bash tests/smoke_qml.sh           # ekransız çalışma alanı testi; Türkçe için NITOREL_SMOKE_LANGUAGE=tr
bash tests/smoke_install.sh       # izole kurulum, başarısız etkinleştirmeden dönüş ve geri yükleme
bash scripts/install.sh           # bu çalışma kopyasını hata olursa otomatik geri dönüşle kurar
```

`scripts/install.sh` mevcut kurulumu yedekler ve Omarchy shell'i kısa süreliğine yeniden başlatır. `bash scripts/rollback.sh <yedek>` yazdırılan yedeği geri yükler.

Çeviri eklemek için `i18n/en.json` dosyasını bir Omarchy dil koduyla `i18n/<kod>.json` olarak kopyalayın ve değerleri çevirin. `%1` yer tutucularını koruyun. Çoğul girdiler dilinizin kullandığı kategorileri alır. `tests/test_qml_safety.py` katalogları ve yer tutucuları denetler.

[Ürün kapsamı](docs/PRODUCT.md) · [Mimari](docs/ARCHITECTURE.md) · [Doğrulama](docs/VERIFICATION.md) · [Nitorel hesap sözleşmesi](docs/MCP-INTEGRATION.md) · [Güvenlik](SECURITY.md) · [Değişiklik günlüğü](CHANGELOG.md)
