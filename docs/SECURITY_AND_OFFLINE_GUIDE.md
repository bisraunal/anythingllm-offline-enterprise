# Kurumsal Güvenlik ve İnternetsiz (Air-Gapped) Çalışma Rehberi

Bu doküman, BT ve Bilgi Güvenliği ekiplerinin `anythingllm-offline-enterprise` kurulumunu denetlemesi ve güvenli şekilde işletmesi için hazırlanmıştır.

## 1. Veri Mahremiyeti ve Dış Trafik Kontrolü
- **Telemetri Kapalı:** `docker-compose.yml` içinde `DISABLE_TELEMETRY=true` varsayılan olarak aktiftir.
- **Harici Embedding İndirmesi Yok:** AnythingLLM'in `native` embedder motoru ilk çalışmada HuggingFace üzerinden model indirmeye çalışabilir. Bu projede `EMBEDDING_ENGINE=ollama` ve `EMBEDDING_BASE_PATH=http://ollama:11434` tanımlanarak tüm vektörleştirme yerel `ollama` konteynerine yönlendirilmiştir.
- **Yerel Vektör Veritabanı:** `VECTOR_DB=lancedb` ile tüm vektörler harici bir bulut veritabanı yerine `./data/anythingllm/storage` altında tutulur.
- **Port İzolasyonu:** `ollama` servisi yalnızca `127.0.0.1:11434` üzerinden host makineye açılır; dış ağa doğrudan model API'si açılmaz.

## 2. Çok Kullanıcılı Mod ve Yetkilendirme (Kurum İçi Paylaşım)
AnythingLLM web arayüzüne ilk girişte:
1. **Multi-User Mode** (Çok Kullanıcılı Mod) aktif edilmelidir.
2. Güçlü bir **Admin** şifresi belirlenmelidir.
3. Departmanlara göre ayrı Workspace'ler (ör. `ik-politikalari`, `hukuk-sozlesmeler`, `bt-dokumanlari`) oluşturulup kullanıcı erişimleri kısıtlanmalıdır.
4. `JWT_SECRET` değeri `.env` dosyasında en az 32 karakterlik rastgele bir değer olmalıdır (`start-offline` scriptleri bunu otomatik üretir).

## 3. HTTPS / Reverse Proxy (Önerilen Üretim Mimarisi)
Kurum içi ağda çalışanların `http://<sunucu-ip>:3001` yerine şifreli bağlantı kullanması için önüne şirket içi sertifikalı bir **Nginx**, **Caddy** veya **Traefik** reverse proxy konumlandırılması önerilir.

## 4. Yedekleme ve Geri Yükleme
Tüm şirket dokümanları, sohbet geçmişleri, kullanıcılar ve vektör indeksi `./data/` klasöründedir:
- Yedek almadan önce tutarlılık için `docker compose stop anythingllm` çalıştırıp `./data/anythingllm` klasörünü arşivleyin, ardından `docker compose start anythingllm` ile devam edin.
- `./data/ollama` yalnızca indirilen model ağırlıklarını içerir; model değişikliği yapılmadıkça tekrar yedeklenmesi gerekmez.

## 5. Tamamen İzole Ağda (Air-Gapped) Doğrulama
1. Kurulumdan sonra sunucuda internet bağlantısını kesin veya güvenlik duvarından giden trafiği engelleyin.
2. `docker compose -f docker-compose.yml up -d --pull never` komutu ile ayağa kalktığını doğrulayın.
3. `python3 tools/anythingllm_cli.py health` ile hem Ollama hem AnythingLLM servislerinin yanıt verdiğini kontrol edin.
4. Örnek bir dahili PDF yükleyip `query` modunda soru sorarak internet olmadan RAG akışını test edin.
