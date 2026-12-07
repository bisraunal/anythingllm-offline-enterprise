# AnythingLLM + Ollama Offline Enterprise Stack

Kurumların ve ekiplerin **internet bağlantısı olmadan (air-gapped / offline)** kendi sunucularında güvenli şekilde yapay zekâ ve şirket içi doküman asistanı (RAG) çalıştırabilmesi için hazırlanmış **Docker tabanlı** tam yerel AI altyapı projesidir.

> **Sıfır veri sızıntısı:** Tüm LLM çıkarımı, metin vektörleştirme (embedding) ve vektör veritabanı (`LanceDB`) tamamen şirket içi sunucuda çalışır. Hiçbir veri veya telemetri dışarıya gönderilmez.

---

## Mimari

```mermaid
flowchart LR
    User["Kurum Çalışanları / Tarayıcı"] -->|":3001"| Web["AnythingLLM (UI + RAG + API)"]
    CLI["tools/anythingllm_cli.py"] -->|"REST API"| Web
    Web -->|"http://ollama:11434 (Chat & Embedding)"| Ollama["Ollama Runtime"]
    Web -->|"Yerel Okuma/Yazma"| Storage["./data/anythingllm/storage (LanceDB + Docs)"]
    Ollama -->|"Yerel Modeller"| Models["./data/ollama (LLM + Embedding Modelleri)"]
```

### Neden Bu Mimari İnternetsiz Çalışır?
1. **Embedding Motoru Ollama'ya Bağlıdır (`EMBEDDING_ENGINE=ollama`):** Varsayılan `native` modda AnythingLLM ilk çalıştırmada internetten embedding modeli indirmeye çalışabilir. Bu projede embedding işlemi de Ollama üzerindeki `nomic-embed-text` modeline yönlendirilmiştir.
2. **Telemetri Devre Dışıdır (`DISABLE_TELEMETRY=true`):** Dışa yönelik anonim kullanım bildirimi gönderilmez.
3. **Offline Paketleme Scriptleri Dahildir:** İnternetli bir makinede Docker imajları (`.tar`) ve Ollama modelleri tek komutla hazırlanıp USB veya iç ağ üzerinden internetsiz sunucuya taşınabilir.

---

## Proje Yapısı

```text
anythingllm-offline-enterprise/
├── docker-compose.yml              # Ana Ollama + AnythingLLM servisleri (CPU uyumlu)
├── docker-compose.gpu.yml          # NVIDIA GPU hızlandırma ek dosyası
├── .env.example                    # Örnek ortam değişkenleri şablonu
├── scripts/
│   ├── prepare-offline-bundle.ps1  # [İnternetli Makine - Windows] İmaj & model paketleme
│   ├── prepare-offline-bundle.sh   # [İnternetli Makine - Linux/Mac] İmaj & model paketleme
│   ├── start-offline.ps1           # [İnternetsiz Sunucu - Windows] Offline başlatma
│   ├── start-offline.sh            # [İnternetsiz Sunucu - Linux/Mac] Offline başlatma
│   ├── pull-models.ps1             # Çevrimiçi ortamda model çekme/güncelleme (Windows)
│   └── pull-models.sh              # Çevrimiçi ortamda model çekme/güncelleme (Linux/Mac)
├── tools/
│   └── anythingllm_cli.py          # Ek paket gerektirmeyen Python CLI yönetim aracı
└── docs/
    └── SECURITY_AND_OFFLINE_GUIDE.md
```

---

## Kurulum Senaryoları

### Senaryo A: Şirket İçi İnternetsiz (Air-Gapped) Sunucuya Kurulum

#### 1. Adım: İnternetli bir bilgisayarda offline paketi hazırlayın
```bash
cp .env.example .env
# İsterseniz .env içinden OLLAMA_MODEL_PREF değerini değiştirin (örn. qwen2.5:7b, llama3.1:8b)
```

**Linux / macOS:**
```bash
chmod +x scripts/*.sh
./scripts/prepare-offline-bundle.sh
```

**Windows (PowerShell):**
```powershell
.\scripts\prepare-offline-bundle.ps1
```

Bu adım:
- Docker imajlarını çeker ve `offline-bundle/ai-stack-images.tar` dosyasına kaydeder.
- Seçili LLM ve embedding modellerini `./data/ollama` klasörüne indirir.

#### 2. Adım: Klasörü internetsiz sunucuya taşıyın ve başlatın
Proje klasörünün tamamını (`offline-bundle/` ve `data/ollama/` dahil) hedef sunucuya kopyalayın.

**Linux / macOS:**
```bash
./scripts/start-offline.sh          # Sadece CPU için
./scripts/start-offline.sh --gpu    # NVIDIA GPU varsa
```

**Windows (PowerShell):**
```powershell
.\scripts\start-offline.ps1         # Sadece CPU için
.\scripts\start-offline.ps1 -Gpu    # NVIDIA GPU varsa
```

Tarayıcıdan `http://localhost:3001` (veya sunucu IP'si `http://<SUNUCU_IP>:3001`) adresine girin.

---

### Senaryo B: İnternetli Makinede Hızlı Başlatma (Geliştirme / Test)

```bash
cp .env.example .env
# .env içindeki JWT_SECRET değerini güçlü bir rastgele metinle değiştirin
docker compose up -d
```

Ardından modelleri çekin:
```bash
# Linux/macOS
./scripts/pull-models.sh

# Windows PowerShell
.\scripts\pull-models.ps1
```

---

## Python CLI Aracı (`tools/anythingllm_cli.py`)

İnternetsiz ortamlarda harici Python kütüphanesi (`pip install`) gerektirmeden çalışması için yalnızca Python standart kütüphanesiyle yazılmıştır.

```bash
# 1. Servis ve model sağlık kontrolü
python tools/anythingllm_cli.py health

# 2. Workspace listeleme (AnythingLLM UI -> Settings -> Developer API üzerinden alınan anahtar gerekir)
python tools/anythingllm_cli.py workspaces

# 3. Şirket dokümanı yükleme ve workspace'e indeksleme
python tools/anythingllm_cli.py upload ./sirket-yonetmeligi.pdf --workspace ik-asistani

# 4. Sadece yüklenen dokümanlara dayalı (RAG query) soru sorma
python tools/anythingllm_cli.py chat -w ik-asistani -m "Yıllık izin devir kuralları nelerdir?" --mode query
```

API anahtarını her seferinde parametre olarak vermemek için `.env` dosyasına `ANYTHINGLLM_API_KEY=...` şeklinde ekleyebilirsiniz.

---

## Donanım Önerileri (Tahmini)

| Model | RAM (CPU Modu) | VRAM (GPU Modu) | Kullanım Alanı |
| :--- | :--- | :--- | :--- |
| `qwen2.5:3b` / `llama3.2:3b` | 8 GB+ | 4 GB+ | Hızlı özetleme, düşük kaynaklı sunucular |
| `qwen2.5:7b` / `llama3.1:8b` | 16 GB+ | 8 GB+ | Genel kurumsal doküman asistanı (Önerilen) |
| `qwen2.5:14b` | 24-32 GB+ | 12-16 GB+ | Karmaşık analiz ve Türkçe/çok dilli metinler |

---

## Güvenlik Notları
Detaylı BT güvenlik kontrol listesi, çok kullanıcılı yetkilendirme ve yedekleme adımları için [docs/SECURITY_AND_OFFLINE_GUIDE.md](docs/SECURITY_AND_OFFLINE_GUIDE.md) dosyasını inceleyin.

## Lisans
[MIT](LICENSE)
