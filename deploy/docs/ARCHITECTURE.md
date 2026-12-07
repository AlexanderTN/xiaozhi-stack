# Robot Xiaozhi và server Pinkgarden: tài liệu kỹ thuật cho người mới

> Tài liệu giải thích toàn bộ hệ thống robot Xiaozhi, từ con chip ESP32-S3 trong robot đến server chạy trên Oracle Cloud.
> Số liệu được lấy từ hệ thống thật ngày **05/12/2026**: log, cơ sở dữ liệu, cấu hình.
> Tài liệu **không** chứa API key, mật khẩu hay token. Chỉ ghi nơi chúng được lưu.

**Cách đọc tài liệu:**

| Phần | Dành cho ai | Trả lời câu hỏi |
|---|---|---|
| [Phần 1 · Tổng quan luồng dữ liệu](#phần-1--tổng-quan-luồng-dữ-liệu) | Mọi người, đọc trước | Khi tôi nói với robot, chuyện gì xảy ra? Dữ liệu gì được gửi đi đâu? |
| [Phần 2 · ESP32-S3 cho người mới](#phần-2--esp32-s3-cho-người-mới) | Ai muốn hiểu phần cứng và firmware | Con chip làm được gì? Nạp code thế nào? Khởi động ra sao? |
| [Phần 3 · Server Xiaozhi trên Oracle](#phần-3--server-xiaozhi-trên-oracle) | Ai vận hành hoặc tùy biến server | Mã nguồn lấy ở đâu? Gồm những gì? Sửa được gì? |
| [Phụ lục · Thuật ngữ](#phụ-lục--thuật-ngữ) | Tra cứu | Nghĩa của các từ viết tắt |

---

## Phần 1 · Tổng quan luồng dữ liệu

### 1.1 Bức tranh lớn trong một phút

Hãy hình dung robot Xiaozhi như một **chiếc điện thoại chỉ biết gọi đến đúng một tổng đài**:

- **Robot** (chip ESP32-S3) là cái điện thoại. Nó có micro, loa và màn hình nhỏ. Nó **không hiểu** bạn nói gì. Nó chỉ thu âm, nén lại, gửi đi, rồi phát lại âm thanh nhận về.
- **Server Xiaozhi trên Oracle** là tổng đài viên. Nó nhận âm thanh, nhờ các dịch vụ AI chuyển giọng nói thành chữ, nghĩ câu trả lời và đọc thành tiếng, rồi gửi âm thanh về robot.
- **Các dịch vụ AI trên mạng** (Groq, Microsoft, Google…) là các chuyên gia mà tổng đài viên gọi hỏi:
  - một người **nghe chép** (ASR);
  - một người **trả lời** (LLM);
  - một người **đọc to** (TTS).

Vì sao chia như vậy? Chip ESP32-S3 chỉ có khoảng **0,5 MB RAM** cộng 8 MB PSRAM. Một mô hình AI như GPT cần hàng chục đến hàng trăm **GB**. Robot không thể tự "nghĩ", nên phải nhờ server.

### 1.2 Sơ đồ tổng thể

```
  NHÀ BẠN                         INTERNET                ORACLE CLOUD (VM ARM64)                          ĐÁM MÂY AI
 ┌───────────────┐                                    ┌──────────────────────────────────────┐
 │ Robot         │ ①HTTPS: "tôi là ai, nối vào đâu?" │  Caddy (cửa ngõ HTTPS, cổng 443)     │
 │ ESP32-S3      │──────────────────────────────────▶│    │                                 │
 │ mic·loa·màn   │ ②WSS: âm thanh Opus + lệnh JSON   │    ├─▶ xiaozhi-server (Python)  ─────┼──▶ Groq Whisper (nghe chép)
 │               │◀═════════════════════════════════▶│    │     VAD·ASR·LLM·TTS·tool         │──▶ Claude Haiku (trả lời)
 └──────┬────────┘                                    │    │        │ hỏi cấu hình            │──▶ Azure TTS (đọc to)
        │ Wi-Fi                                       │    │        ▼                         │──▶ Gemini (tóm tắt nền)
 ┌──────┴────────┐                                    │    └─▶ manager-api + console (Java)   │──▶ QWeather, tin tức…
 │ Router nhà    │                                    │            │            │             │
 └───────────────┘                                    │         MySQL        Redis            │
 ┌───────────────┐ ③HTTPS: cấu hình robot             │      (lưu trữ)     (bộ đệm)           │
 │ Trình duyệt   │──────────────────────────────────▶│                                       │
 └───────────────┘                                    └──────────────────────────────────────┘
```

Robot có **ba loại kết nối**:
1. **OTA** (HTTPS): hỏi server một lần khi khởi động.
2. **WebSocket** (WSS): kết nối giữ mở suốt phiên trò chuyện, chở âm thanh hai chiều.
3. Bạn cấu hình robot qua **console** trên trình duyệt. Robot không nối trực tiếp với console.

### 1.3 Ai làm việc gì

| Việc | Robot (ESP32-S3) | Server Oracle | Dịch vụ AI |
|---|---|---|---|
| Thu âm, phát âm thanh | ✅ | | |
| Khử tiếng vọng, lọc ồn | ✅ | | |
| Nghe **từ đánh thức** | ✅ (chạy ngay trên chip) | | |
| Nén/giải nén âm thanh Opus | ✅ | ✅ | |
| Phát hiện người dùng đã nói xong (VAD) | | ✅ (Silero VAD) | |
| Giọng nói → chữ (ASR) | | gửi đi | ✅ Groq Whisper |
| Hiểu và trả lời (LLM) | | gửi đi | ✅ Claude Haiku 5.5 (qua gateway vilao.ai) |
| Chữ → giọng nói (TTS) | | gửi đi | ✅ Azure AI Speech (từ 05/12; trước đó là Edge TTS) |
| Thực thi công cụ trên robot (âm lượng, báo thức, giá vàng…) | ✅ (MCP server) | điều phối | |
| Thực thi công cụ trên server (thời tiết…) | | ✅ | ✅ QWeather |
| Lưu lịch sử, cấu hình | | ✅ MySQL | |
| Hiện chữ và biểu cảm trên màn hình | ✅ | gửi lệnh | |

### 1.4 Từ lúc cắm điện đến lúc sẵn sàng (tóm tắt)

Chi tiết phần cứng ở [Phần 2](#27-quá-trình-khởi-động-boot-từng-bước). Ở đây chỉ là thứ tự các bước:

| # | Bước | Ở đâu | Dữ liệu |
|---|---|---|---|
| 1 | Chip khởi động: ROM → bootloader → firmware | Robot | (không có mạng) |
| 2 | Khởi tạo micro, loa, màn hình, đọc cài đặt Wi-Fi từ bộ nhớ NVS | Robot | |
| 3 | Kết nối Wi-Fi nhà bạn, lấy địa chỉ IP | Robot ↔ router | DHCP |
| 4 | **Gọi OTA**: `POST https://xiaozhi.pinkgarden.dev/xiaozhi/ota/` | Robot → manager-api | JSON khoảng 1–2 KB: địa chỉ MAC, loại board, phiên bản firmware `2.4.2.1`, thông tin chip |
| 5 | Server trả: địa chỉ WebSocket, token, giờ chuẩn, bản firmware mới (nếu có), mã kích hoạt (nếu robot chưa được đăng ký) | manager-api → Robot | JSON |
| 6 | Robot vào **trạng thái chờ** (idle) và nghe từ đánh thức **ngay trên chip** | Robot | **Không gửi gì lên mạng** |

Ở trạng thái chờ, robot **không gửi âm thanh đi đâu cả**. Âm thanh chỉ rời khỏi robot sau khi bạn nói đúng từ đánh thức hoặc bấm nút.

### 1.5 Hành trình của một câu nói: từng bước

Ví dụ: bạn nói *"Mấy giờ rồi?"*.

#### Giai đoạn A: trên robot

1. **Sóng âm → số.** Micro biến dao động không khí thành tín hiệu điện. Bộ chuyển đổi ADC đo tín hiệu **16.000 lần mỗi giây** (16 kHz), mỗi lần là một số 16-bit. Kết quả là luồng **PCM** khoảng **32 KB mỗi giây**.
2. **Làm sạch âm thanh.** Bộ xử lý âm thanh AFE của Espressif chạy trên chip:
   - **khử tiếng vọng (AEC)**: trừ đi tiếng chính robot đang phát ra loa;
   - **lọc ồn (NS)**.
3. **Nghe từ đánh thức.** Mô hình **WakeNet** chạy liên tục trên chip. Khi nhận ra từ đánh thức, robot bật đèn hoặc đổi màn hình sang "đang nghe".
4. **Mở phiên** (nếu chưa mở):
   - kết nối `wss://xiaozhi.pinkgarden.dev/xiaozhi/v1/`;
   - gửi `hello`;
   - nhận lại `session_id`.
5. **Báo bắt đầu nghe.** Robot gửi JSON `{"type":"listen","state":"start","mode":"auto"}`.
6. **Nén Opus.** Robot cắt âm thanh thành các khung **60 ms**, mỗi khung 960 mẫu. Codec **Opus** nén mỗi khung xuống chỉ vài chục đến khoảng trăm byte. Nhờ vậy dữ liệu giảm khoảng **10–20 lần** so với PCM.
7. **Gửi liên tục.** Mỗi khung là một **message nhị phân** WebSocket, tức khoảng **16–17 gói mỗi giây**, cỡ **1–3 KB/s**. Robot không tự biết bạn đã nói xong. Ở chế độ `auto`, nó cứ gửi cho đến khi server báo dừng.

#### Giai đoạn B: trên server Oracle

8. **Giải mã.** Server nhận gói Opus và giải nén lại thành PCM 16 kHz.
9. **VAD: phát hiện nói xong.** Mô hình **Silero VAD** chấm từng đoạn nhỏ: "có tiếng người" hay "im lặng".
   - Ngưỡng: `threshold = 0.5`.
   - Khi im lặng liên tục **700 ms** (`min_silence_duration_ms`), server coi như **câu đã kết thúc**.
10. **ASR: giọng → chữ.**
    - Toàn bộ PCM của câu được ghi thành file **WAV** (ví dụ 3 giây ≈ 96 KB) trong `tmp/`.
    - File được gửi tới **Groq Whisper** (`whisper-large-v3-turbo`) kèm `language=vi`.
    - Groq trả về chữ: `"Mấy giờ rồi?"`. Mất khoảng **0,35 giây**.
    - **Lọc câu ảo giác.** Whisper đôi khi "nghe" tiếng ồn hoặc im lặng thành một câu cuối video YouTube, ví dụ *"Cảm ơn các bạn đã theo dõi và hẹn gặp lại"*. Server so chữ với danh sách trong `core/utils/asr_hallucination.py`. Nếu khớp thì **bỏ qua**: không gửi LLM, log ghi `Ignored ASR hallucination`, và robot tiếp tục nghe.
    - Server gửi chữ đó xuống robot: `{"type":"stt","text":"Mấy giờ rồi?"}`, để robot hiện lên màn hình.
11. **LLM: nghĩ câu trả lời.** Server gửi tới **Claude Haiku 5.5** qua gateway `api.vilao.ai` (kiểu OpenAI-compatible):
    - **system prompt**: tính cách, ngôn ngữ, ngày giờ hiện tại, vị trí;
    - **lịch sử** của phiên;
    - **danh sách công cụ**: 16 tool của robot và các plugin của server;
    - câu hỏi của bạn.

    LLM trả lời **từng mẩu chữ** (streaming). Mất khoảng **0,4–1 giây** đến mẩu đầu tiên. Nếu cần, LLM có thể **gọi công cụ** (xem mục 1.8).
12. **Cắt câu.** Có đủ một câu (gặp dấu `.`, `!`, `?`…) là server gửi đi đọc ngay, không chờ LLM viết hết đoạn.
13. **TTS: chữ → giọng.**
    - Mỗi câu được gửi tới **Azure AI Speech** (region `eastus`), giọng `vi-VN-HoaiMyNeural`, và trả về file **MP3**. Mất khoảng **0,8 giây** mỗi câu.
    - Server chuyển MP3 → PCM 24 kHz → **Opus** khung 60 ms.

#### Giai đoạn C: quay về robot

14. **Gửi âm thanh xuống.** Server gửi theo thứ tự:
    - `{"type":"tts","state":"start"}`;
    - `{"type":"tts","state":"sentence_start","text":"Bây giờ là 9 giờ tối."}`: robot hiện chữ;
    - `{"type":"llm","emotion":"happy"}`: robot đổi biểu cảm;
    - các gói Opus;
    - cuối cùng `{"type":"tts","state":"stop"}`.
15. **Phát loa.** Robot giải nén Opus → PCM → I2S → mạch khuếch đại → **loa**.
16. **Nghe tiếp.** Phát xong, robot tự gửi lại `listen start` để nghe câu kế tiếp (chế độ hội thoại liên tục).
17. **Lưu lịch sử** (chạy nền). Server gửi chữ và âm thanh của cả hai phía về manager-api để lưu vào MySQL. Bạn xem được trong console, mục *Chat history*.

### 1.6 Bảng dữ liệu đi qua mạng

| Dữ liệu | Từ → Đến | Giao thức | Định dạng | Kích thước điển hình |
|---|---|---|---|---|
| Yêu cầu OTA | Robot → Oracle (manager-api) | HTTPS POST | JSON | khoảng 1–2 KB, chỉ khi khởi động |
| Phản hồi OTA | Oracle → Robot | HTTPS | JSON: url WebSocket, token, giờ, firmware, mã kích hoạt | khoảng 1 KB |
| File firmware mới | Oracle → Robot | HTTPS | `.bin` | vài MB, chỉ khi có bản mới |
| Mở WebSocket | Robot → Oracle | WSS | Header: `Authorization: Bearer <token>`, `Device-Id: <MAC>`, `Client-Id`, `Protocol-Version: 1` | |
| `hello` | 2 chiều | WSS text | JSON | khoảng 200 B |
| Danh sách tool MCP | Robot → Oracle | WSS text | JSON-RPC 2.0 | khoảng 10 KB, một lần mỗi phiên |
| **Giọng bạn nói** | Robot → Oracle | WSS binary | **Opus 16 kHz mono, khung 60 ms** | khoảng 1–3 KB/s |
| Lệnh `listen` / `abort` | Robot → Oracle | WSS text | JSON | khoảng 100 B |
| Chữ nhận dạng (`stt`) | Oracle → Robot | WSS text | JSON | khoảng 100 B |
| Biểu cảm (`llm`) | Oracle → Robot | WSS text | JSON | khoảng 50 B |
| **Giọng robot trả lời** | Oracle → Robot | WSS binary | **Opus 24 kHz mono, khung 60 ms** | khoảng 2–4 KB/s |
| Gọi tool trên robot | Oracle → Robot → Oracle | WSS text | JSON-RPC `tools/call` | khoảng 200 B – 2 KB |
| File WAV câu nói | Oracle → Groq | HTTPS multipart | WAV PCM 16 kHz 16-bit | khoảng 32 KB mỗi giây nói |
| Prompt + lịch sử + tool | Oracle → Groq | HTTPS JSON (SSE stream) | Chat Completions | khoảng 10–30 KB mỗi lượt |
| Một câu cần đọc | Oracle → Microsoft | HTTPS / WebSocket | SSML / văn bản | khoảng 0,1–1 KB |
| Âm thanh đọc | Microsoft → Oracle | | MP3 24 kHz | khoảng 6 KB mỗi giây nói |

**Robot không bao giờ nói chuyện trực tiếp với Groq, Microsoft hay Google.** Mọi thứ đều đi qua server Oracle. Vì vậy các API key chỉ nằm trên server, không nằm trong robot.

### 1.7 Ví dụ thật lấy từ log server

Trích log ngày 05/12/2026. Đã bỏ token và key, chú thích bằng tiếng Việt.

```
17:27:45  conn - Headers: {host: xiaozhi.pinkgarden.dev, device-id: 7c:4f:ad:ba:ee:64,
          protocol-version: 1, authorization: Bearer ***}             ← robot mở WebSocket
17:27:45  0.0526 s, async fetch of differentiated config succeeded     ← server lấy cấu hình agent từ manager-api (53 ms)
17:27:45  Received hello: {"type":"hello","version":1,"features":{"mcp":true},
          "audio_params":{"format":"opus","sample_rate":16000,"channels":1,"frame_duration":60}}
17:27:45  Received mcp: {"serverInfo":{"name":"ostb-xiaozhi-3st","version":"2.4.2.1"}}
                                                                       ← robot tự giới thiệu là một MCP server
17:31:29  Received listen: {"type":"listen","state":"start","mode":"auto"}   ← bắt đầu nghe
   …      (robot gửi liên tục các gói Opus; người dùng nói; VAD chờ 700 ms im lặng)
17:31:44  asr.openai - file path: tmp/asr_base_<session>_<id>.wav      ← đã ghép xong file WAV, gửi Groq
17:31:44  asr.base   - Text: Cảm ơn                                     ← Groq trả chữ
17:31:44  LLM received user message: Cảm ơn                            ← gửi LLM
17:31:48  TTS failed (attempt 1): You're welcome … No audio was received ← Edge TTS lỗi, thử lại
   …      (thử lại 5 lần, mỗi lần khoảng 2,5 s)
17:32:03  Sending audio message: SentenceType.FIRST, Happy to help     ← câu đầu tiên được gửi xuống robot
17:32:04  Sending audio message: SentenceType.LAST                     ← hết lượt
17:32:06  Received listen: {"state":"start","mode":"auto"}             ← robot nghe câu tiếp theo
```

Đọc log này ta thấy:
- Từ ASR đến LLM gần như tức thì.
- Phần lớn thời gian bị mất ở **TTS**, vì Edge TTS liên tục lỗi.
- Robot trả lời **bằng tiếng Anh** ("You're welcome"). Đây là lỗi cấu hình, **đã sửa ngày 05/12**. Xem [mục 3.19](#319-vấn-đề-đã-biết-và-việc-còn-mở).

**Log hiện tại (05/12 23:03), sau khi chuyển sang Claude Haiku + Azure TTS:**

```
23:02:42  Received listen: {"state":"start","mode":"auto"}            ← bắt đầu nghe
23:03:00  asr.base   - Text: Mà công mã tấn công cùng lúc 6 vùng của đối thủ.
23:03:00  LLM received user message: …                               ← gửi Claude Haiku (vilao.ai)
23:03:06  Sending first voice segment: Hì                            ← câu đầu (LLM mất khoảng 6 s)
23:03:07  TTS succeeded: Hì, retried 0 times                         ← Azure: không lỗi lần nào
23:03:07  Sending audio: nghe hơi lạ nha, công mã mà đánh cùng lúc 6 vùng thì là kiểu chiến thuật gì vậy?
23:03:09  Sending audio: Cậu đang nói về cờ vua, cờ tướng hay một trò chơi nào đó à?
23:03:19  Received listen: {"state":"start"}                          ← robot nghe tiếp
23:03:20  asr.base   - Text: Cảm ơn các bạn đã theo dõi và hẹn gặp lại.   ← ẢO GIÁC của Whisper (chỉ ~1 s tiếng ồn)
23:03:23  Executing tool: handle_exit_intent                         ← LLM tưởng là lời tạm biệt → robot tự tắt
```

Đọc log này ta thấy:
- Trả lời đã bằng **tiếng Việt tự nhiên**, và Azure TTS không lỗi lần nào.
- Câu *"Cảm ơn các bạn đã theo dõi…"* không phải người dùng nói. Từ bản vá ngày 05/12, câu này **bị lọc** và chỉ còn một dòng `Ignored ASR hallucination` trong log.
- Câu trả lời đầu tiên của phiên mất khoảng **6 s** ở LLM; các lượt sau khoảng 3 s. Xem lỗi 11 ở [mục 3.19](#319-vấn-đề-đã-biết-và-việc-còn-mở).

### 1.8 Khi LLM gọi công cụ: ví dụ "tăng âm lượng lên 80"

```
Server → LLM      : câu hỏi + danh sách 16 tool của robot
LLM    → Server   : tool_call: self_audio_speaker_set_volume {"volume": 80}
Server → Robot    : {"type":"mcp","payload":{"jsonrpc":"2.0","method":"tools/call",
                     "params":{"name":"self.audio_speaker.set_volume","arguments":{"volume":80}},"id":7}}
Robot             : chỉnh âm lượng phần cứng
Robot  → Server   : {"type":"mcp","payload":{"jsonrpc":"2.0","id":7,"result":{"content":[{"type":"text","text":"true"}]}}}
Server → LLM      : kết quả tool
LLM    → Server   : "Mình đã tăng âm lượng lên 80 rồi nhé."
Server → Robot    : TTS câu trả lời (Opus)
```

Có hai loại công cụ:
- **Công cụ của robot**: âm lượng, báo thức, giá vàng SJC, xổ số, tin VnExpress, nhạc… Chúng được **viết trong firmware** và chạy trên robot.
- **Công cụ của server**: thời tiết, tin tức newsnow… Chúng chạy trên Oracle, và robot không hề biết.

### 1.9 Thời gian của một lượt trả lời

| Đoạn | Trước đây (Edge TTS) | Hiện tại (Azure TTS) |
|---|---|---|
| Chờ phát hiện nói xong (VAD) | 0,7 s (cố định) | 0,7 s |
| ASR Groq | khoảng 0,35 s | khoảng 0,35 s |
| LLM đến câu đầu | 0,4–1 s (Groq, nhưng hay phải chờ vì giới hạn token) | 1–2 s (Claude Haiku 5.5 qua vilao.ai) |
| TTS câu đầu | **6–16 s, hay lỗi** | **khoảng 0,6–1,1 s** (đo thật, region `eastus`) |
| Mạng robot ↔ Oracle | khoảng 0,05–0,2 s | như cũ |
| **Tổng, từ lúc nói xong đến lúc nghe tiếng** | **khoảng 8–18 s** | **khoảng 2–3 s** khi thử riêng; trên robot đo được **3–4 s**, riêng câu đầu tiên của phiên khoảng **7 s** |

Ghi chú: LLM trên robot chậm hơn khi thử riêng vì mỗi request mang theo prompt dài khoảng 8.000 ký tự và danh sách 16 tool của robot cùng các plugin; request đầu của phiên thường chậm nhất.

### 1.10 Quyền riêng tư: dữ liệu nào **không** bị gửi đi

- Khi robot ở trạng thái chờ, âm thanh **không rời khỏi chip**. Từ đánh thức được nhận dạng ngay trên robot.
- Robot không có API key nào, nên không thể tự gửi dữ liệu cho dịch vụ AI.
- Những thứ server **có lưu** (vì `chat_history_conf=2`):
  - chữ và âm thanh của các lượt trò chuyện trong MySQL (bảng `ai_agent_chat_history`, `ai_agent_chat_audio`);
  - file âm thanh tạm, bị xóa ngay sau khi dùng (`delete_audio=true`).
- Câu nói được gửi tới Groq, Microsoft và Google theo điều khoản của từng dịch vụ. Gemini free tier có thể dùng dữ liệu để cải thiện mô hình.

---

## Phần 2 · ESP32-S3 cho người mới

### 2.1 Vi điều khiển là gì?

**Máy tính hay điện thoại** chạy một hệ điều hành lớn (Windows, Android, Linux), có nhiều GB RAM, và chạy cùng lúc rất nhiều ứng dụng.

**Vi điều khiển** (microcontroller, MCU) là một máy tính tí hon gói gọn trong **một con chip** giá vài đô la:

- chỉ chạy **một chương trình duy nhất**, gọi là **firmware**, do bạn nạp vào;
- bật lên là chạy ngay, trong chưa tới 1 giây;
- tiêu thụ rất ít điện;
- điều khiển trực tiếp phần cứng qua các **chân GPIO**: đèn, nút bấm, micro, loa, cảm biến, động cơ…

**ESP32-S3** là một vi điều khiển của hãng **Espressif** (Thượng Hải). Điểm đặc biệt của nó là **tích hợp sẵn Wi-Fi và Bluetooth** cùng khả năng tăng tốc AI nhỏ. Vì vậy nó rất hợp làm "não" cho thiết bị IoT và robot giọng nói.

### 2.2 Thông số và ý nghĩa

| Thông số | ESP32-S3 | Hiểu đơn giản |
|---|---|---|
| CPU | 2 nhân **Xtensa LX7**, tới **240 MHz** | Nhanh cỡ máy tính năm 1997. Đủ để xử lý âm thanh và giao diện màn hình nhỏ |
| RAM trong chip (SRAM) | **512 KB** | Bộ nhớ làm việc tốc độ cao, rất nhỏ (bằng khoảng 1/16.000 RAM điện thoại) |
| PSRAM gắn ngoài | thường **8 MB** | RAM phụ, chậm hơn, dùng cho bộ đệm âm thanh và hình ảnh |
| Flash gắn ngoài | thường **16 MB** | "Ổ cứng" chứa firmware, mô hình từ đánh thức, phông chữ, cài đặt |
| Wi-Fi | 802.11 b/g/n, **2,4 GHz** | **Không** hỗ trợ Wi-Fi 5 GHz. Router phải bật băng 2,4 GHz |
| Bluetooth | **Bluetooth 5 LE** (năng lượng thấp) | Không có Bluetooth "cổ điển", nên không làm loa Bluetooth A2DP được |
| Tăng tốc AI | Lệnh **vector (SIMD)** | Chạy được mô hình AI tí hon: từ đánh thức, nhận diện vài lệnh, nhận diện khuôn mặt đơn giản |
| GPIO | tới **45 chân** | Gắn nút, LED, cảm biến, động cơ… |
| Giao tiếp | I2S (âm thanh), I2C, SPI, UART, USB, ADC, cảm ứng chạm, giao diện LCD, giao diện camera | "Cổng cắm" cho đủ loại linh kiện |
| USB | USB OTG và USB Serial/JTAG | Cắm USB-C vào máy tính để nạp code và xem log, không cần mạch chuyển đổi riêng |
| Tiết kiệm điện | Chế độ ngủ sâu tiêu thụ vài µA | Chạy pin được lâu khi ít dùng |
| Giá | khoảng 3–5 USD mỗi module | Rẻ |

Ví dụ module phổ biến: **ESP32-S3-WROOM-1-N16R8** nghĩa là có 16 MB Flash và 8 MB PSRAM.

### 2.3 ESP32-S3 làm được gì và không làm được gì

**Làm tốt:**
- Thu âm và phát âm thanh chất lượng giọng nói, xử lý âm thanh thời gian thực (khử vọng, lọc ồn).
- Nhận dạng **từ đánh thức** và vài chục **lệnh giọng nói cố định** ngay trên chip, không cần mạng (thư viện ESP-SR: WakeNet, MultiNet).
- Kết nối Wi-Fi, gọi HTTPS, giữ WebSocket hoặc MQTT, tự cập nhật firmware qua mạng (OTA).
- Vẽ giao diện trên màn hình LCD/OLED nhỏ bằng thư viện **LVGL**: biểu cảm, chữ, hình.
- Đọc cảm biến (nhiệt độ, chuyển động…), điều khiển LED, relay, động cơ servo.
- Chụp ảnh với camera nhỏ (ví dụ OV2640) và gửi lên server để AI "nhìn".

**Không làm được, nên mới cần server:**
- Chạy mô hình ngôn ngữ lớn (LLM). Không đủ RAM, cần hàng chục GB.
- Nhận dạng giọng nói **tự do** chất lượng cao cho tiếng Việt (ASR như Whisper).
- Tổng hợp giọng nói tự nhiên (TTS neural).
- Chạy Linux, Python hay Docker. Firmware viết bằng **C/C++** trên hệ điều hành thời gian thực **FreeRTOS**.

### 2.4 Bên trong một robot Xiaozhi điển hình

```
                 ┌─────────────────────────── Bo mạch robot ──────────────────────────┐
 Micro MEMS ──I2S──▶│                                                                  │
 (INMP441 hoặc      │                       ESP32-S3                                   │──SPI──▶ Màn hình LCD/OLED
  codec ES7210)     │   ┌────────┐ ┌────────┐ ┌──────────┐ ┌───────────────┐          │        (ST7789, SSD1306…)
                    │   │ Nhân 0 │ │ Nhân 1 │ │ Wi-Fi/BLE│ │ SRAM 512 KB   │          │──GPIO─▶ Nút bấm, LED RGB
 Loa ◀── Ampli ◀─I2S─│   └────────┘ └────────┘ └──────────┘ └───────────────┘          │
 (MAX98357A hoặc    │           │ SPI/QSPI/OPI                                         │──I2C──▶ Cảm biến / codec
  codec ES8311)     │     ┌─────┴──────┐  ┌──────────┐                                 │
                    │     │ Flash 16 MB│  │PSRAM 8 MB│                                 │──USB-C─▶ Máy tính (nạp code, log)
                    │     └────────────┘  └──────────┘                                 │
                    └──────────────────────────────┬───────────────────────────────────┘
                                                  │
                                     Pin Li-ion + mạch sạc (tùy mẫu)
```

| Linh kiện | Nhiệm vụ | Giao tiếp với chip |
|---|---|---|
| **Micro MEMS** hoặc **codec ADC** | Thu tiếng, chuyển thành số | **I2S**: đường truyền âm thanh số chuyên dụng |
| **Ampli Class-D** hoặc **codec DAC** + loa | Biến số thành tiếng | I2S |
| **Codec âm thanh** (ES8311, ES7210…) | Gộp micro, loa và chỉnh âm lượng phần cứng; một số codec có đường "tham chiếu" để khử vọng | I2S (âm thanh) + I2C (lệnh cài đặt) |
| **Màn hình** | Hiện biểu cảm, chữ, trạng thái | SPI hoặc I2C |
| **Nút BOOT/nút nói** | Bấm để nói, ngắt lời, vào chế độ nạp code | GPIO |
| **LED** | Báo trạng thái | GPIO hoặc RMT |
| **Pin + mạch sạc** | Chạy không dây | ADC đo điện áp pin |

Robot của bạn tự giới thiệu với server bằng tên firmware **`ostb-xiaozhi-3st`**, phiên bản **2.4.2.1**. Đây là bản firmware **tùy biến cho người Việt**, có các tool VnExpress, giá vàng SJC, xổ số, radio, kể truyện. Bản này dựa trên dự án mã nguồn mở xiaozhi-esp32. Sơ đồ chân và linh kiện cụ thể tùy nhà sản xuất bo mạch. Bảng trên là cấu hình **điển hình**.

### 2.5 Firmware Xiaozhi: mã nguồn, ngôn ngữ, cấu trúc

| Mục | Chi tiết |
|---|---|
| Dự án gốc | **xiaozhi-esp32**: `https://github.com/78/xiaozhi-esp32` (tác giả "虾哥" / 78), giấy phép **MIT** |
| Ngôn ngữ | **C++** |
| Bộ công cụ | **ESP-IDF** (Espressif IoT Development Framework, bản 5.x) |
| Hệ điều hành trên chip | **FreeRTOS**: chia việc thành nhiều "task" chạy song song |
| Hỗ trợ | Hơn 70 mẫu bo mạch; chip ESP32-S3, ESP32-C3, ESP32-C6, ESP32-P4 |

Các khối chính trong firmware:

| Khối | Việc làm |
|---|---|
| `main.cc` → `Application` | Điểm khởi đầu; điều phối toàn bộ máy trạng thái của robot |
| `boards/<tên-board>/` | Mô tả phần cứng từng mẫu: chân nào nối micro, loa, màn hình, nút |
| `audio/` (AudioService, codecs) | Đọc/ghi I2S, AFE (khử vọng, lọc ồn), từ đánh thức, mã hóa/giải mã **Opus** |
| `protocols/` | Giao thức với server: **WebSocket** (đang dùng) hoặc **MQTT + UDP** |
| `ota.cc` | Gọi OTA, kiểm tra firmware mới, nhận mã kích hoạt |
| `display/` | Giao diện LVGL: biểu cảm, chữ phụ đề, trạng thái pin và Wi-Fi |
| `mcp_server.cc` | Khai báo và thực thi các **tool** mà AI được phép gọi |
| `settings` (NVS) | Lưu Wi-Fi, địa chỉ server, âm lượng… vào flash |
| `assets/` | Mô hình từ đánh thức, phông chữ, hình biểu cảm, âm thanh hệ thống |

### 2.6 Bộ nhớ flash được chia thế nào (bảng phân vùng)

Flash 16 MB được chia thành các **phân vùng** (partition), giống như chia ổ cứng thành nhiều ổ đĩa. Bảng điển hình của Xiaozhi:

```
 Địa chỉ    ┌──────────────────────────────┐
 0x0000     │ Bootloader (khoảng 20–30 KB) │  chương trình mồi, chạy đầu tiên
 0x8000     │ Bảng phân vùng               │  "mục lục" của flash
 0x9000     │ nvs        (khoảng 16 KB)    │  cài đặt: Wi-Fi, âm lượng, UUID…
            │ otadata    (8 KB)            │  ghi "đang dùng ota_0 hay ota_1"
            │ phy_init   (4 KB)            │  hiệu chỉnh sóng radio
            │ ota_0      (khoảng 4 MB)     │  firmware bản A
            │ ota_1      (khoảng 4 MB)     │  firmware bản B
            │ assets     (phần còn lại)    │  mô hình từ đánh thức, phông, ảnh
            └──────────────────────────────┘
```

**Vì sao có 2 phân vùng ota_0 và ota_1?** Khi cập nhật qua mạng, firmware mới được ghi vào phân vùng **đang không dùng**. Ghi xong và kiểm tra hợp lệ, robot mới đổi `otadata` sang phân vùng mới rồi khởi động lại. Nếu mất điện giữa chừng, robot vẫn còn bản cũ để chạy. Robot **không bị "brick"**.

### 2.7 Quá trình khởi động (boot) từng bước

```
 Cắm điện / nhấn RESET
        │
        ▼
 ① ROM bootloader (khắc cứng trong chip, không sửa được)
        │  đọc "chân strapping" GPIO0:
        ├── GPIO0 = thấp (đang giữ nút BOOT) ──▶ CHẾ ĐỘ NẠP CODE: chờ lệnh qua USB
        ▼
 ② Second-stage bootloader (trong flash, địa chỉ 0x0)
        │  đọc bảng phân vùng ở 0x8000
        │  đọc otadata → chọn ota_0 hay ota_1
        │  kiểm tra checksum/chữ ký của firmware
        ▼
 ③ Nạp firmware: ánh xạ flash vào bộ nhớ (chạy trực tiếp từ flash qua cache – XIP)
        ▼
 ④ ESP-IDF khởi tạo: đồng hồ, PSRAM, heap, FreeRTOS → gọi app_main()
        ▼
 ⑤ Ứng dụng Xiaozhi:
     a. Khởi tạo board: chân I2S, codec, màn hình, nút, LED       → màn hình hiện logo
     b. Đọc NVS: có cấu hình Wi-Fi chưa?
          ├── chưa ──▶ bật điểm phát Wi-Fi "Xiaozhi-XXXX" để cài đặt (mục 2.9)
          ▼
     c. Kết nối Wi-Fi, đồng bộ giờ
     d. Gọi OTA → nhận địa chỉ WebSocket, token, firmware mới, mã kích hoạt
          ├── có firmware mới ──▶ tải về ota_1, đổi otadata, khởi động lại
          ├── chưa kích hoạt ──▶ đọc và hiện mã 6 số, chờ bạn nhập vào console
          ▼
     e. Nạp mô hình từ đánh thức, khởi động các task âm thanh
     f. Phát âm "sẵn sàng" → trạng thái IDLE (chờ)
```

Toàn bộ quá trình mất khoảng **3–8 giây**. Phần lâu nhất là kết nối Wi-Fi và gọi OTA.

### 2.8 Nạp code (flash firmware): 3 cách

Khi muốn thay firmware, ví dụ cập nhật hoặc đổi sang bản khác:

> **Cảnh báo:** robot của bạn đang chạy firmware tùy biến tiếng Việt `ostb-xiaozhi-3st`. Nếu nạp firmware xiaozhi-esp32 **gốc**, bạn sẽ **mất** các tool VnExpress, giá vàng, xổ số, radio… Hãy chắc chắn bạn có file firmware của nhà cung cấp trước khi nạp đè.

**Cách 1: Nạp qua trình duyệt (dễ nhất)**
1. Dùng Chrome hoặc Edge (hỗ trợ Web Serial).
2. Mở trang flasher của nhà cung cấp firmware, hoặc **ESP Launchpad** của Espressif.
3. Cắm robot vào máy tính bằng cáp **USB-C có dây dữ liệu**.
4. Chọn cổng COM và bấm Flash. Trang sẽ ghi file `merged-binary.bin` vào địa chỉ `0x0`.

**Cách 2: Dùng công cụ `esptool`** (Python, mọi hệ điều hành):

```bash
pip install esptool
```

```bash
esptool.py --chip esp32s3 --port /dev/ttyACM0 -b 921600 write_flash 0x0 merged-binary.bin
```

Trên Windows thay `/dev/ttyACM0` bằng `COM5` hoặc cổng tương ứng. Nếu báo không kết nối được: **giữ nút BOOT**, nhấn rồi thả **RESET**, sau đó thả BOOT để vào chế độ nạp.

**Cách 3: Tự build từ mã nguồn** (khi muốn sửa firmware):
1. Cài **ESP-IDF 5.x** (theo hướng dẫn của Espressif hoặc qua extension ESP-IDF trên VS Code).
2. Lấy mã nguồn:

```bash
git clone https://github.com/78/xiaozhi-esp32.git
```

3. Chọn chip:

```bash
idf.py set-target esp32s3
```

4. Mở `idf.py menuconfig` → **Xiaozhi Assistant**. Chọn **Board Type** đúng mẫu, **OTA URL** (`https://xiaozhi.pinkgarden.dev/xiaozhi/ota/`) và ngôn ngữ.
5. Build, nạp và xem log:

```bash
idf.py build flash monitor
```

**Cách 4: OTA qua mạng.** Không cần cáp. Tải file `.bin` lên console → *OTA management*. Lần khởi động sau, robot tự tải về và cài. Robot tự cập nhật nếu `auto_update` của thiết bị đang bật.

**Xem log của robot** để gỡ lỗi: cắm USB rồi chạy `idf.py monitor`, hoặc dùng bất kỳ phần mềm serial nào ở tốc độ 115200. Log sẽ hiện các dòng như `Wifi connected`, `OTA`, `Websocket connected`, `STATE: listening`…

### 2.9 Lần đầu dùng: cài Wi-Fi và kích hoạt

1. Lần đầu bật, robot chưa biết Wi-Fi nào. Nó tự phát một mạng Wi-Fi tên **`Xiaozhi-XXXX`** và đọc hướng dẫn.
2. Dùng điện thoại kết nối vào mạng đó. Trang cài đặt tự mở, hoặc bạn mở `http://192.168.4.1`.
3. Chọn Wi-Fi nhà bạn (**phải là 2,4 GHz**) và nhập mật khẩu. Robot lưu vào **NVS** rồi khởi động lại.
4. Robot gọi OTA. Vì chưa được đăng ký, server trả **mã 6 số**. Robot đọc to mã đó và hiện lên màn hình.
5. Vào **console.pinkgarden.dev** → Agents → **Add device** → nhập mã. Robot giờ đã thuộc agent `TamAgent`.
6. Muốn đổi Wi-Fi sau này: thường là giữ nút hoặc nhấn nhiều lần khi khởi động để vào lại chế độ cài Wi-Fi. Cách làm cụ thể tùy board.

### 2.10 Bên trong firmware khi đang chạy

FreeRTOS chạy song song nhiều **task**, giống các "luồng" trong máy tính:

| Task | Việc làm liên tục |
|---|---|
| Audio input | Đọc PCM từ micro qua I2S, khoảng mỗi 10–30 ms |
| AFE / Wake word | Khử vọng, lọc ồn, chạy WakeNet tìm từ đánh thức |
| Opus encoder | Nén khung 60 ms rồi đẩy vào hàng đợi gửi |
| Network | Giữ WebSocket, gửi gói Opus, nhận JSON và gói âm thanh |
| Opus decoder + Audio output | Giải nén âm thanh server gửi về, đẩy ra loa |
| Display (LVGL) | Vẽ biểu cảm, phụ đề, biểu tượng pin và Wi-Fi |
| Main loop / Application | Máy trạng thái, xử lý nút bấm và lệnh từ server |

**Máy trạng thái** (state machine) của robot:

```
 Starting ─▶ WifiConfiguring (nếu chưa có Wi-Fi)
    │
    ▼
 Activating (OTA, mã kích hoạt) ─▶ Upgrading (nếu có firmware mới)
    │
    ▼
 ┌──────▶ Idle ──(từ đánh thức / bấm nút)──▶ Connecting ──▶ Listening ──(server gửi tts start)──▶ Speaking
 │                                                              ▲                                    │
 │                                                              └────────(tts stop, hội thoại tiếp)──┘
 └───────────────(hết hội thoại / 120 s im lặng / "tạm biệt")───────────────────────────────────────┘
```

**Ba chế độ nghe:**

| Chế độ | Cách hoạt động | Robot này |
|---|---|---|
| `auto` | Robot gửi âm thanh liên tục, **server** dùng VAD quyết định khi nào bạn nói xong | ✅ đang dùng |
| `manual` | Bấm giữ nút để nói, thả nút là robot gửi `listen stop` | |
| `realtime` | Nghe cả khi đang nói, cho phép ngắt lời bằng giọng. Cần khử vọng tốt | |

### 2.11 Âm thanh trên robot: từ sóng âm đến gói Opus

| Khái niệm | Giải thích | Giá trị ở robot này |
|---|---|---|
| **Tần số lấy mẫu** (sample rate) | Số lần đo âm thanh mỗi giây. Giọng người cần khoảng 8–16 kHz | Thu 16.000 lần/s; phát 24.000 lần/s |
| **Độ sâu bit** | Độ chính xác mỗi lần đo | 16-bit |
| **Kênh** | Mono (1) hay stereo (2) | Mono |
| **PCM** | Âm thanh "thô", chưa nén | 16 kHz × 16 bit = 256 kbit/s = **32 KB/s** |
| **Opus** | Codec nén âm thanh độ trễ thấp, rất tốt cho giọng nói (dùng trong Zoom, Discord, WhatsApp) | Khoảng 1–3 KB/s, nhỏ hơn khoảng 10–20 lần |
| **Khung** (frame) | Một miếng âm thanh nén độc lập | 60 ms = 960 mẫu → 1 gói WebSocket |

Vì sao không gửi PCM thô? Wi-Fi gia đình thừa sức chở 32 KB/s, nhưng nén Opus giúp:
- **ít trễ hơn** khi mạng chập chờn;
- **ít tốn băng thông** cho server;
- chuẩn chung với hệ sinh thái Xiaozhi.

**Protocol-Version: 1** nghĩa là mỗi message nhị phân chỉ chứa **đúng một gói Opus**, không có header. Bản 2 và 3 thêm header có timestamp, phục vụ đồng bộ và khử vọng phía server.

### 2.12 Robot là một "MCP server"

**MCP** (Model Context Protocol) là chuẩn để AI biết "có những công cụ nào và gọi chúng ra sao". Firmware Xiaozhi tự đóng vai **MCP server**:
1. Khi mở phiên, server Oracle hỏi `tools/list`.
2. Robot trả về danh sách tool, mỗi tool có tên, mô tả và tham số kiểu JSON Schema.
3. Khi LLM muốn dùng, server gửi `tools/call` và robot thực thi bằng C++ ngay trên chip.

16 tool của robot này: `self.get_device_status`, `self.audio_speaker.set_volume`, `self.screen.set_brightness`, `self.screen.set_theme`, 3 kênh phát nhạc, radio, kể truyện, thumbnail bài hát, tin VnExpress (2 tool), giá vàng SJC, xổ số, báo thức, chế độ màn hình.

Server tự đổi dấu `.` trong tên thành `_` để hợp lệ với LLM, ví dụ `self_audio_speaker_set_volume`. Chi tiết ở [mục 3.10](#310-công-cụ-mcp-của-robot-và-plugin-của-server).

### 2.13 Có thể tùy biến gì trên robot

| Muốn | Cách làm | Độ khó |
|---|---|---|
| Đổi server mà robot kết nối | Đổi **OTA URL** (menuconfig hoặc trang cài đặt của firmware). Server trả WebSocket URL qua OTA | Dễ |
| Đổi Wi-Fi | Vào lại chế độ cài Wi-Fi (mục 2.9) | Dễ |
| Đổi giọng, tính cách, ngôn ngữ, AI | **Không cần sửa robot**. Làm trên console (Phần 3) | Dễ |
| Thêm tool mới chạy **trên server** (gọi API web…) | Viết plugin Python trên server ([mục 3.12](#312-tùy-biến-được-gì-3-cấp-độ)) | Trung bình |
| Thêm tool điều khiển **phần cứng** (LED, servo, cảm biến) | Sửa firmware: đăng ký tool trong `McpServer` bằng C++, build lại | Khó |
| Đổi từ đánh thức | Chọn mô hình WakeNet khác trong menuconfig (danh sách có sẵn), hoặc đặt từ tùy chỉnh trên chip hỗ trợ | Khó |
| Đổi biểu cảm, giao diện màn hình | Sửa phần `display/` (LVGL) và assets | Khó |
| Hỗ trợ bo mạch mới | Tạo thư mục `boards/<tên>/` khai báo chân | Khó |

---

## Phần 3 · Server Xiaozhi trên Oracle

### 3.1 Dự án mã nguồn mở xiaozhi-esp32-server

| Mục | Chi tiết |
|---|---|
| Tên | **xiaozhi-esp32-server** |
| Nguồn | `https://github.com/xinnan-tech/xiaozhi-esp32-server` |
| Tác giả | Nhóm xinnan-tech (Trung Quốc), cộng đồng đóng góp |
| Giấy phép | **MIT**: được dùng, sửa, thương mại hóa; chỉ cần giữ thông báo bản quyền |
| Phiên bản đang chạy | **0.9.7** (hiện trong mỗi dòng log: `[0.9.7-…]`) |
| Quan hệ với firmware | Là backend **thay thế** cho server chính thức `xiaozhi.me` của dự án firmware xiaozhi-esp32. Robot nói cùng một giao thức |
| Mã nguồn trên VM | `/home/ubuntu/xiaozhi-server/src/` (bản tải về, **không** phải git clone) |

Dự án gồm các thành phần (thư mục `src/main/`):

| Thư mục | Ngôn ngữ | Vai trò | Đang dùng |
|---|---|---|---|
| `xiaozhi-server/` | **Python 3** (asyncio) | Lõi hội thoại: WebSocket, VAD, ASR, LLM, TTS, tool | ✅ |
| `manager-api/` | **Java 21, Spring Boot** | API quản trị: OTA, kích hoạt, agent, model, lịch sử | ✅ |
| `manager-web/` | **Vue 2 + Element UI** | Giao diện console trên web | ✅ (đã dịch tiếng Anh) |
| `manager-mobile/` | uni-app (Vue 3) | App quản trị trên điện thoại | ✗ |
| `digital-human/` | | Giao diện nhân vật ảo | ✗ |

### 3.2 Hai chế độ triển khai: simple và full

| | **Simple** (chỉ server) | **Full** (server + console) ← **đang dùng** |
|---|---|---|
| Container | 1 (`xiaozhi-esp32-server`) | 4 (server, web, MySQL, Redis) |
| Cấu hình | Sửa file `data/.config.yaml` bằng tay | Giao diện web, lưu trong MySQL |
| Nhiều robot, mỗi robot một tính cách | Khó | Có: mỗi robot gắn với một **agent** |
| Kích hoạt bằng mã 6 số | Không | Có |
| Lịch sử chat, OTA firmware | Không | Có |
| RAM | khoảng 1–2 GB | khoảng 2–3 GB |

VM này chạy simple mode từ 19/10/2026, rồi lên full mode. Bản cấu hình cũ lưu ở `backups/20261019-155234/`.

### 3.3 Hạ tầng VM Oracle

| Thuộc tính | Giá trị |
|---|---|
| Nhà cung cấp | Oracle Cloud, máy Ampere **ARM64 (aarch64)** |
| Kernel | Linux 6.17.0-1018-oracle (Ubuntu) |
| CPU / RAM | 2 vCPU / 11 GiB (khoảng 5 GiB còn trống) |
| Ổ đĩa | 193 GB (đã dùng 26%) |
| Thư mục dự án | `/home/ubuntu/xiaozhi-server` |
| Múi giờ container | `Asia/Ho_Chi_Minh` |

VM này còn chạy các dịch vụ khác:
- **sky-rooms**: web, api, booking, postgres và **Caddy**;
- **open-webui**.

Xiaozhi **dùng chung Caddy** của sky-rooms làm cửa ngõ HTTPS.

Cây thư mục dự án:

```
/home/ubuntu/xiaozhi-server/
├── docker-compose.yml        # định nghĩa 5 container (full mode + MCP access point)
├── Dockerfile-web-i18n       # build console tiếng Anh
├── .env                      # mật khẩu (quyền 600)
├── data/.config.yaml         # cấu hình tối thiểu của server Python
├── models/SenseVoiceSmall/   # mô hình ASR FunASR (không dùng cho tiếng Việt)
├── music/                    # nhạc cho plugin play_music (trống)
├── mcp-endpoint/data/        # khóa bí mật của MCP access point (file root, quyền 600)
├── mysql/data/               # dữ liệu MySQL
├── uploadfile/               # firmware OTA, file tải lên
├── src/                      # mã nguồn xiaozhi-esp32-server (đã vá)
├── patches/                  # mọi chỉnh sửa mã nguồn, dạng .patch
├── backups/                  # sao lưu DB và cấu hình
├── english-only.sql          # script dịch tên model trong DB
└── docs/                     # tài liệu (file này)
```

Mã nguồn MCP access point nằm riêng ở `/home/ubuntu/mcp-endpoint-server` (bản git `0f9302f`), xem [mục 3.10](#310-công-cụ-mcp-của-robot-và-plugin-của-server).

### 3.4 Mạng, tên miền, Caddy

**Mạng Docker:**
- **`xiaozhi-server_default`**: mạng nội bộ của 5 container. MySQL và Redis **chỉ** nằm ở đây, không mở cổng ra ngoài.
- **`sky-rooms_default`** (external): server và web tham gia thêm mạng này để Caddy gọi được bằng tên container.
- Các cổng 8000, 8002, 8003 và 8004 chỉ mở trên **`127.0.0.1`** của VM. Từ Internet chỉ vào được qua Caddy (80/443).

**Định tuyến Caddy:**

| Tên miền / đường dẫn | Đích | Mục đích |
|---|---|---|
| `xiaozhi.pinkgarden.dev/xiaozhi/v1/*` | `xiaozhi-esp32-server:8000` | WebSocket thoại của robot |
| `xiaozhi.pinkgarden.dev/xiaozhi/ota/*` | `xiaozhi-esp32-server-web:8002` | OTA và kích hoạt (manager-api) |
| `xiaozhi.pinkgarden.dev/mcp_endpoint/*` | `mcp-endpoint-server:8004` | MCP access point: nối tool MCP bên ngoài vào agent |
| `xiaozhi.pinkgarden.dev` (còn lại) | `xiaozhi-esp32-server:8003` | HTTP của server: vision explain, MCP vision |
| `console.pinkgarden.dev` | `xiaozhi-esp32-server-web:8002` | Console: giao diện và API |

File cấu hình Caddy: `/home/ubuntu/sky-rooms/deploy/Caddyfile` (thuộc dự án sky-rooms, Caddy cũng phục vụ trang booking). Caddy chạy với `admin off`, nên muốn áp cấu hình mới phải **restart container** `sky-rooms-caddy-1` (mất kết nối khoảng 1–2 giây). Trước khi restart, kiểm tra cú pháp:

```bash
docker cp /home/ubuntu/sky-rooms/deploy/Caddyfile sky-rooms-caddy-1:/tmp/Caddyfile.new
docker exec sky-rooms-caddy-1 caddy validate --config /tmp/Caddyfile.new --adapter caddyfile
docker restart sky-rooms-caddy-1
```

> **Lưu ý (06/12):** file Caddyfile trên đĩa từng bị ghi đè bằng bản cũ **không có** các khối `xiaozhi.pinkgarden.dev` và `console.pinkgarden.dev`. Caddy vẫn chạy được chỉ nhờ còn giữ bản cũ trong bộ nhớ; nếu restart lúc đó, robot và console sẽ mất kết nối. Đã thêm lại các khối này (bản trước khi sửa: `Caddyfile.bak-20261206-*-before-xiaozhi-restore`). Khi dự án sky-rooms deploy lại, cần kiểm tra file còn giữ các khối xiaozhi.

Caddy tự xin và gia hạn chứng chỉ **Let's Encrypt**. Robot luôn nói chuyện qua kết nối mã hóa TLS (`https://`, `wss://`).

Các tham số địa chỉ trong DB (`sys_params`):
- `server.websocket` = `wss://xiaozhi.pinkgarden.dev/xiaozhi/v1/`
- `server.ota` = `https://xiaozhi.pinkgarden.dev/xiaozhi/ota/`
- `server.fronted_url` = `https://console.pinkgarden.dev`
- `server.mcp_endpoint` = `https://xiaozhi.pinkgarden.dev/mcp_endpoint/health?key=<khóa bí mật>` (từ 06/12)

### 3.5 Các container

**① `xiaozhi-esp32-server`: lõi hội thoại (Python)**
- Image `local/xiaozhi-esp32-server:server`, build từ `src/Dockerfile-server` và có các patch ở mục 3.13.
- Cổng 8000 (WebSocket) và 8003 (HTTP).
- Volume: `./data`, `./models/SenseVoiceSmall/model.pt`, `./music`.
- `data/.config.yaml` chỉ có vài dòng: cổng, địa chỉ manager-api và secret. Mọi cấu hình khác lấy từ console.

```yaml
server:
  ip: 0.0.0.0
  port: 8000
  http_port: 8003
  vision_explain: https://xiaozhi.pinkgarden.dev/mcp/vision/explain
manager-api:
  url: http://xiaozhi-esp32-server-web:8002/xiaozhi
  secret: <server.secret – không ghi ở đây>
prompt_template: agent-base-prompt.txt
```

**② `xiaozhi-esp32-server-web`: console + manager-api**
- Image `local/xiaozhi-esp32-server:web-i18n`.
- Chứa **nginx** (phục vụ giao diện Vue) và **manager-api** (Java), cổng 8002.
- `Dockerfile-web-i18n` dùng 2 bước:
  1. `node:18` build lại `manager-web` đã dịch tiếng Anh.
  2. Chép đè lên image gốc `web-upstream-20261015`.
- Volume `./uploadfile`.
- Các nhóm API chính (prefix `/xiaozhi`):
  - `/ota/`: cho robot;
  - `/config/server-base`, `/config/agent-models`: cho server Python, xác thực bằng `server.secret`;
  - `/agent/*`, `/device/*`, `/models/*`, `/ttsVoice/*`: cho console;
  - `/agent/chat-history/report`: nhận lịch sử chat.

**③ `xiaozhi-esp32-server-db`: MySQL 8.4**
- Bảng mã `utf8mb4`, để tiếng Việt lưu đúng.
- Dữ liệu ở `./mysql/data`.
- Cấu trúc bảng do **Liquibase** trong manager-api tự tạo và nâng cấp.

**④ `xiaozhi-esp32-server-redis`: Redis 8.0**
- Bộ nhớ đệm, không lưu xuống đĩa.
- Chứa: cache cấu hình model/agent, mã kích hoạt, phiên đăng nhập console.

**⑤ `mcp-endpoint-server`: MCP access point (thêm 06/12)**
- Image `local/mcp-endpoint-server:latest` (= tag `0f9302f`), build từ mã nguồn [xinnan-tech/mcp-endpoint-server](https://github.com/xinnan-tech/mcp-endpoint-server) ở `/home/ubuntu/mcp-endpoint-server`. Python FastAPI, khoảng 1.700 dòng, MIT.
- Cổng 8004, chỉ trong VM; ra ngoài qua Caddy ở đường dẫn `/mcp_endpoint/*`.
- Volume `./mcp-endpoint/data`: file `.mcp-endpoint-server.cfg` chứa **khóa bí mật 32 ký tự**, tự sinh ở lần chạy đầu.
- Không có DB: chỉ giữ các kết nối WebSocket trong bộ nhớ và chuyển tiếp tin nhắn. Chi tiết ở [mục 3.10](#310-công-cụ-mcp-của-robot-và-plugin-của-server).

### 3.6 Bên trong xiaozhi-server: các file quan trọng

| Đường dẫn (`src/main/xiaozhi-server/`) | Vai trò |
|---|---|
| `app.py` | Điểm khởi đầu: nạp config, chạy WebSocket server (8000) và HTTP server (8003) |
| `core/websocket_server.py` | Nhận kết nối, kiểm tra token, tạo **một `ConnectionHandler` cho mỗi robot** |
| `core/connection.py` | **Trái tim**: vòng đời phiên, nạp cấu hình riêng, hàm `chat()`, gọi tool, timeout, lưu lịch sử |
| `core/handle/textMessageProcessor.py` | Phân loại message JSON theo `type` (`hello`, `listen`, `abort`, `mcp`…) |
| `core/handle/receiveAudioHandle.py` | Nhận Opus → PCM → VAD → khi nói xong thì gọi ASR |
| `core/handle/sendAudioHandle.py` | Gửi `tts start/sentence_start/stop`, biểu cảm và gói Opus xuống robot |
| `core/providers/` | Các "nhà cung cấp" AI (mục 3.7) |
| `core/utils/` | Tiện ích: chuyển đổi âm thanh, cắt câu, factory tạo provider, **bộ lọc câu ảo giác của ASR** (`asr_hallucination.py`, tự viết) |
| `plugins_func/functions/` | Plugin (tool) chạy trên server |
| `plugins_func/register.py` | Bộ đăng ký tool: `@register_function` |
| `agent-base-prompt.txt` | Khung **system prompt**, có các biến `{{language}}`, giờ, vị trí… |
| `config/` | Logger, đọc cấu hình từ file hoặc manager-api |

Luồng gọi hàm khi có một câu nói:

```
websocket_server ─▶ ConnectionHandler.handle_connection
   └─ _route_message
        ├─ text  ─▶ textMessageProcessor ─▶ helloHandle / listen / abort / mcp …
        └─ bytes ─▶ receiveAudioHandle
                      ├─ decode Opus → PCM
                      ├─ vad.is_vad()  (Silero)
                      └─ nói xong ─▶ asr.speech_to_text()  ─▶ startToChat()
                                                                 └─ connection.chat(text)
                                                                      ├─ llm.response_with_functions()  (stream)
                                                                      ├─ tool_calls ─▶ plugin / MCP robot ─▶ chat() lần 2
                                                                      └─ từng câu ─▶ tts.text_to_speak()
                                                                                     └─ sendAudioHandle ─▶ robot
```

### 3.7 Kiến trúc "provider": thay AI như thay pin

Mỗi loại AI là một thư mục trong `core/providers/`. Mỗi file `.py` trong đó là một nhà cung cấp:

| Loại | Thư mục | Ví dụ provider có sẵn |
|---|---|---|
| VAD | `vad/` | `silero` |
| ASR | `asr/` | `openai` (dùng cho Groq), `fun_local`, `doubao`, `tencent`, `aliyun`, `sherpa_onnx_local`, `vosk`… |
| LLM | `llm/` | `openai` (mọi API tương thích OpenAI: Groq, NVIDIA, DeepSeek…), `gemini`, `ollama`, `dify`, `coze`… |
| TTS | `tts/` | `edge`, **`azure` (tự viết)**, `openai`, `doubao`, `aliyun`, `minimax`, `fishspeech`, `gpt_sovits`, `custom`… |
| Memory | `memory/` | `nomem`, `mem_local_short`, `mem_report_only`, `mem0ai`, `powermem` |
| Intent | `intent/` | `function_call`, `intent_llm`, `nointent` |
| VLLM | `vllm/` | `openai` (Zhipu GLM-4V, Qwen-VL…) |

**Cách server chọn provider:**
1. Cấu hình của agent có trường `type`, ví dụ `"type": "azure"`.
2. Hàm `create_instance(type)` trong `core/utils/tts.py` sẽ nạp file `core/providers/tts/azure.py` và tạo lớp `TTSProvider` trong đó.
3. Mọi provider cùng loại đều kế thừa một lớp cha, ví dụ `TTSProviderBase`. Lớp cha lo phần chung (hàng đợi, cắt câu, thử lại, chuyển Opus). Provider chỉ cần viết hàm cốt lõi, ví dụ `text_to_speak(text, output_file)`.

### 3.8 Cấu hình đi từ console đến server

```
 Console (trình duyệt) ──lưu──▶ manager-api ──ghi──▶ MySQL
                                     └──cache──▶ Redis (model:*, agent*, *config*, *voice*)

 Robot kết nối ─▶ xiaozhi-server ──POST /xiaozhi/config/agent-models {macAddress,…}──▶ manager-api
                                   (Authorization: Bearer server.secret)        mất khoảng 50 ms
                     ◀── JSON: VAD/ASR/LLM/SLM/TTS/Memory/Intent/VLLM + prompt + giọng + plugin
```

Cần nhớ:
1. **Đổi trong console sẽ có hiệu lực từ phiên kế tiếp**, tức lần robot kết nối lại. Phiên đang chạy không đổi.
2. Nếu sửa thẳng trong MySQL (không qua console), phải **xóa cache Redis** (mục 3.17).
3. Giọng chọn cho agent (`tts_voice_id`) được gửi xuống dưới tên `private_voice` và đè lên giọng mặc định của model TTS.
4. Tham số chung (`sys_params`: timeout, log, từ đánh thức…) được server lấy một lần lúc khởi động.

### 3.9 Các module AI đang dùng

Cấu hình của agent **`TamAgent`**, gắn với robot `7c:4f:ad:ba:ee:64`:

| Loại | ID cấu hình | `type` | Endpoint / model | Ghi chú |
|---|---|---|---|---|
| VAD | `VAD_SileroVAD` | silero | Chạy cục bộ trên VM | `threshold 0.5`, im lặng `700 ms` |
| ASR | `ASR_GroqASR` | openai | `api.groq.com/openai/v1/audio/transcriptions` · `whisper-large-v3-turbo` | `language=vi` |
| LLM (**đang dùng**) | `LLM_ClaudeHaiku` | openai | `api.vilao.ai/v1` · `occ/claude-haiku-5-5` | Gateway bên thứ ba, OpenAI-compatible; khoảng 1–2 s đến chữ đầu; function calling OK |
| LLM (dự phòng) | `LLM_GroqLLM` | openai | `api.groq.com/openai/v1` · `openai/gpt-oss-120b` | Free tier 8.000 token/phút |
| LLM (chưa dùng) | `LLM_ClaudeLLM` | **claude** | API Anthropic trực tiếp (SDK chính thức) · `claude-opus-5-5` | Đang tắt; cần Anthropic API key. Provider `core/providers/llm/claude/claude.py` |
| SLM | `LLM_GeminiLLM` | gemini | `gemini-3.5-flash-lite` | Tác vụ nền: tóm tắt, đặt tiêu đề lịch sử |
| TTS (**đang dùng**) | `TTS_AzureTTS` | azure | `eastus.tts.speech.microsoft.com` · gói **Free F0** | giọng `vi-VN-HoaiMyNeural`, khoảng 0,8 s mỗi câu |
| TTS (dự phòng) | `TTS_EdgeTTS` | edge | Endpoint không chính thức của Edge | giọng tiếng Việt chậm, hay lỗi, không dùng nữa |
| Intent | `Intent_function_call` | function_call | Dùng chính LLM | |
| Memory | `Memory_mem_report_only` | mem_report_only | | Chỉ lưu lịch sử |
| VLLM | `VLLM_ChatGLMVLLM` | openai | `open.bigmodel.cn` · `glm-4v-flash` | Khi robot có camera |

**Vì sao chọn những dịch vụ này?**
- **FunASR SenseVoice** (có sẵn, chạy cục bộ) **không hỗ trợ tiếng Việt**: chỉ có zh, en, yue, ja, ko. Vì vậy dùng **Groq Whisper**.
- **Groq** chạy model trên chip LPU, rất nhanh. LLM trả lời nhanh hơn Gemini free tier (giới hạn 5 lượt/phút).
- **Edge TTS** miễn phí nhưng giọng tiếng Việt rất chậm và hay lỗi. **Azure AI Speech** dùng cùng giọng HoaiMy, có SLA, gói F0 miễn phí 500.000 ký tự mỗi tháng.

**Giọng đã thêm** (`ai_tts_voice`):

| ID | Model | Giọng |
|---|---|---|
| 2129000000000000001 | Edge | HoaiMy (VN, nữ) |
| 2129000000000000002 | Edge | NamMinh (VN, nam) |
| 2129000000000000011 | Azure | HoaiMy (VN, nữ): **đang dùng** |
| 2129000000000000012 | Azure | NamMinh (VN, nam) |
| 2129000000000000013 | Azure | Aria (US, nữ) |

### 3.10 Công cụ: MCP của robot và plugin của server

LLM nhìn thấy **một danh sách tool chung**, gộp từ hai nguồn:

**Tool của robot (MCP, 16 tool):** xem [mục 2.12](#212-robot-là-một-mcp-server). Server chỉ chuyển tiếp lời gọi xuống robot.

**Plugin của server** (bật cho agent trong bảng `ai_agent_plugin_mapping`):

| Plugin | File | Ghi chú |
|---|---|---|
| Thời tiết | `plugins_func/functions/get_weather.py` | QWeather. Thành phố mặc định vẫn là **广州 (Quảng Châu)** |
| Tin tức | `get_news_from_newsnow.py` | Nguồn tin Trung Quốc |
| Nhạc | `play_music.py` | Phát file trong `./music` (đang trống) |

Ngoài ra còn các tool nội bộ luôn có: `get_time`, `get_lunar` (âm lịch), `handle_exit_intent` (kết thúc hội thoại), `change_role`…

#### MCP access point: nối tool của bạn vào agent (bật từ 06/12)

Đây là nguồn tool **thứ ba**. Bạn viết một MCP server bất kỳ (Python, Node…), chạy ở **bất cứ đâu có Internet** (laptop, máy ở nhà, VM khác), và nó tự nối vào agent. Không cần sửa code xiaozhi, không cần build lại image.

**Cách các bên nối với nhau:**

```
MCP server của bạn ──(stdio)── mcp_pipe.py ──wss──▶ /mcp_endpoint/mcp/?token=…   ┐
  (ví dụ calculator.py, chạy trên laptop)                                        │  mcp-endpoint-server
                                                                                 │  (chuyển tiếp theo agent)
xiaozhi-server  ──────────────────────────wss──▶ /mcp_endpoint/call/?token=… ◀──┘
  (mỗi khi robot kết nối)          manager-api cũng gọi /call/ để liệt kê tool cho console
```

- **Token** gắn với từng agent: là `{"agentId": md5(id agent)}` được mã hóa AES bằng khóa bí mật. Ai có địa chỉ chứa token đều nối được tool vào agent đó, nên **giữ kín địa chỉ này**.
- Khi robot kết nối, xiaozhi-server nhận địa chỉ `/call/` từ manager-api (trường `mcp_endpoint` trong cấu hình agent), hỏi danh sách tool qua đó, rồi gộp vào danh sách tool cho LLM như tool của robot.
- Tool mới có hiệu lực từ **phiên kết nối tiếp theo** của robot.

**Đã cấu hình:**
1. Container `mcp-endpoint-server` (mục 3.5 ⑤) và route Caddy `/mcp_endpoint/*` (mục 3.4).
2. `sys_params`: `server.mcp_endpoint` = `https://xiaozhi.pinkgarden.dev/mcp_endpoint/health?key=…`. Dùng địa chỉ **công khai** (không dùng IP nội bộ `172.x` như hướng dẫn gốc) vì manager-api tạo địa chỉ cho agent từ chính URL này, và tool bên ngoài phải tới được nó.
3. `sys_params` `system-web.menu`: bật `features.mcpAccessPoint.enabled = true` (trong console: Params Dictionary → System Function Config → MCP access point).

**Lấy địa chỉ cho agent:** Console → Agents → TamAgent → **Config Role** → nút **Edit Functions** (cạnh Intent Recognition) → cuối hộp thoại có mục **MCP access point** với địa chỉ dạng `wss://xiaozhi.pinkgarden.dev/mcp_endpoint/mcp/?token=…`.

**Thử với công cụ máy tính mẫu (chạy trên laptop):**

```bash
git clone https://github.com/78/mcp-calculator.git
cd mcp-calculator
python3 -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt
export MCP_ENDPOINT='wss://xiaozhi.pinkgarden.dev/mcp_endpoint/mcp/?token=...'   # dán địa chỉ từ console
python mcp_pipe.py calculator.py
```

Sau đó trong hộp thoại Edit Functions bấm làm mới trạng thái MCP: danh sách tool sẽ có `calculator`. Tắt robot rồi bật lại (hoặc đợi phiên mới), hỏi *"123 nhân 456 bằng mấy?"*; log server sẽ có `Executing tool: calculator`.

**Tự viết tool:** dùng thư viện `fastmcp`, mỗi hàm Python gắn `@mcp.tool()` là một tool; docstring chính là mô tả để LLM biết khi nào gọi. Viết mô tả bằng tiếng Việt hoặc tiếng Anh đều được. Chạy bằng `mcp_pipe.py` như trên. Nhiều tool có thể khai báo trong `mcp_config.json` để một tiến trình chạy hết.

**Lưu ý an toàn:**
- Tool chạy trên máy của bạn với quyền của bạn. LLM quyết định tham số, và lời nói của người dùng có thể dẫn LLM gọi tool theo cách không mong muốn. Ví dụ `calculator.py` mẫu dùng `eval()`, chỉ nên chạy để thử, không để chạy lâu dài.
- Không viết tool có thể xóa file, gửi tiền, mở cửa… mà không có bước xác nhận.

### 3.11 Cơ sở dữ liệu MySQL

Database `xiaozhi_esp32_server`, gồm 30 bảng. Các bảng quan trọng:

| Bảng | Nội dung |
|---|---|
| `ai_agent` | Agent: prompt, ngôn ngữ, các model đã chọn, giọng, `chat_history_conf` |
| `ai_device` | Robot: MAC, board, phiên bản firmware, `agent_id`, lần kết nối cuối |
| `ai_model_provider` | **Khuôn** cho từng loại provider: các ô nhập hiện trên console |
| `ai_model_config` | **Bản cấu hình cụ thể**: `config_json` chứa type, url, model, api_key |
| `ai_tts_voice` | Danh sách giọng của từng model TTS |
| `ai_agent_plugin_mapping` | Plugin nào bật cho agent nào, kèm tham số |
| `ai_agent_chat_history` / `_audio` / `_title` | Lịch sử chat (khoảng 185 dòng), âm thanh, tiêu đề |
| `ai_ota` | Firmware để OTA |
| `sys_params` | Tham số hệ thống (URL, timeout, log, secret…) |
| `sys_user`, `sys_user_token` | Tài khoản console (đã tắt đăng ký mới) |

```
ai_device.agent_id ──▶ ai_agent ──┬─▶ ai_model_config (asr/llm/slm/tts/…) ──▶ ai_model_provider (khuôn)
                                  ├─▶ ai_tts_voice (tts_voice_id)
                                  └─▶ ai_agent_plugin_mapping ──▶ plugin
```

### 3.12 Tùy biến được gì: 3 cấp độ

**Cấp 1: không cần code (trên console)**

| Muốn | Ở đâu trong console |
|---|---|
| Đổi tính cách, cách xưng hô, ngôn ngữ trả lời | Agents → *Configure role* → System prompt, **Language** (ô này quyết định ngôn ngữ robot trả lời, vì nó được điền vào `{{language}}` trong khung prompt) |
| Đổi AI nghe/nghĩ/đọc | Agents → chọn ASR / LLM / TTS |
| Đổi giọng đọc, tốc độ, âm lượng | Agents → Voice; Models → TTS |
| Thêm API key, đổi model | Models → chọn loại → Edit |
| Bật/tắt plugin, đổi thành phố thời tiết | Agents → Edit functions |
| Từ đánh thức, lời chào, thời gian tự ngắt | Params (`sys_params`) |
| Tải firmware OTA | OTA management |
| Xem lịch sử trò chuyện | Agents → Chat history |

**Cấp 2: sửa ít code Python** (rồi build lại image, xem mục 3.17)

*Ví dụ A: thêm một tool chạy trên server.* Tạo file `plugins_func/functions/get_usd_rate.py`:

```python
import requests
from plugins_func.register import register_function, ToolType, ActionResponse, Action

desc = {
    "type": "function",
    "function": {
        "name": "get_usd_rate",
        "description": "Lấy tỷ giá USD/VND hiện tại. Dùng khi người dùng hỏi giá đô la.",
        "parameters": {"type": "object", "properties": {}, "required": []},
    },
}

@register_function("get_usd_rate", desc, ToolType.WAIT)
def get_usd_rate():
    rate = requests.get("https://open.er-api.com/v6/latest/USD", timeout=5).json()["rates"]["VND"]
    # REQLLM: đưa kết quả cho LLM để nó nói thành câu tự nhiên
    return ActionResponse(Action.REQLLM, f"1 USD = {rate:,.0f} VND", None)
```

Sau đó khai báo plugin trong `ai_model_provider` (loại Plugin) để nó hiện trên console, hoặc thêm vào danh sách function của agent.

- `ToolType.WAIT`: chờ hàm chạy xong.
- `Action.REQLLM`: gửi kết quả cho LLM diễn đạt.
- `Action.RESPONSE`: đọc thẳng kết quả.

*Ví dụ B: thêm nhà cung cấp AI mới.* File `core/providers/tts/azure.py` được viết theo đúng cách này:
1. Viết lớp `TTSProvider(TTSProviderBase)` với hàm `text_to_speak`.
2. Thêm dòng `ai_model_provider` (khuôn ô nhập) và `ai_model_config` (bản cấu hình) trong DB.
3. Chọn nó trong console.

*Ví dụ C: sửa khung prompt chung.* Sửa `agent-base-prompt.txt`, ví dụ phần chỉ thị ngôn ngữ, quy tắc dùng tool, cách xưng hô mặc định.

**Cấp 3: sửa sâu**
- Đổi luồng hội thoại, ví dụ cho phép ngắt lời, đổi cách cắt câu: `core/connection.py`, `core/handle/*`.
- Thêm API hay màn hình mới cho console: `manager-api` (Java) và `manager-web` (Vue).
- Hỗ trợ giao thức MQTT + UDP cho nhiều robot: triển khai thêm **MQTT gateway** của dự án.
- Chạy ASR, LLM hoặc TTS **cục bộ** trên VM để không phụ thuộc cloud: ví dụ Ollama, sherpa-onnx, Piper. VM 2 vCPU ARM thì sẽ chậm.

### 3.13 Các tùy biến đã làm (patches)

Mọi thay đổi mã nguồn đều được lưu thành patch trong `patches/` để áp lại được khi nâng cấp:

| Patch | Phạm vi | Nội dung |
|---|---|---|
| `web-i18n-en.patch` | manager-web (Vue) | Dịch các chữ tiếng Trung còn sót trên console; mặc định tiếng Anh |
| `server-logs-en.patch` | xiaozhi-server | Dịch log và thông báo sang tiếng Anh |
| `server-gemini-fix.patch` | `core/providers/llm/gemini/gemini.py` | Lọc JSON Schema của tool MCP (bỏ `minimum`/`maximum`/`default`…, đổi `type` dạng mảng thành `nullable`) để thư viện Gemini không từ chối |
| `server-asr-language.patch` | `core/providers/asr/openai.py` | Thêm tham số `language` (ví dụ `vi`) cho ASR kiểu OpenAI/Groq; thêm timeout và thông báo lỗi rõ hơn |
| `server-azure-tts.patch` | `core/providers/tts/azure.py` (mới) | Provider Azure AI Speech, tự chuẩn hóa region ("East US" → `eastus`) |
| `server-claude-llm.patch` | `core/providers/llm/claude/claude.py` (mới) | Provider Claude dùng SDK `anthropic` chính thức: chuyển lịch sử dạng OpenAI sang Messages API, stream chữ, gọi tool, xử lý thinking (`drop_block`) và refusal fallback. Chưa dùng vì chưa có Anthropic key |
| `server-asr-hallucination-filter.patch` | `core/providers/asr/base.py`, `core/utils/asr_hallucination.py` (mới) | Bỏ qua các câu Whisper hay "bịa" khi gặp tiếng ồn (lời chào cuối video YouTube, "đăng ký kênh", "thanks for watching"…), để chúng không tới LLM và không làm robot tự tắt. Thêm câu mới vào `HALLUCINATION_PHRASES` |
| `server-prompt-vi.patch` | `agent-base-prompt.txt` | Bỏ các câu mẫu tiếng Anh cứng ("Goodbye", "Hi there", "I'm here"…). Lời tạm biệt viết theo `{{language}}`. Khi ngôn ngữ là Vietnamese thì dùng ví dụ tiếng Việt. Thêm quy tắc "cảm ơn" không phải là lời tạm biệt |

Các thay đổi **chỉ trong dữ liệu**, không có patch:
- Ô `language` cho ASR.
- Provider và model Azure.
- Model `LLM_GroqLLM`.
- Agent dùng LLM `LLM_ClaudeHaiku` (do người dùng tạo trong console: Claude Haiku 5.5 qua vilao.ai) và TTS `TTS_AzureTTS`; model `LLM_ClaudeLLM` (gọi thẳng Anthropic) đã tạo nhưng đang tắt.
- 5 giọng mới.
- Prompt nhân vật của `TamAgent`: viết lại hoàn toàn bằng tiếng Việt (cô bạn Gen Z ở Sài Gòn), thay cho bản dịch "cô gái Đài Loan" có chèn câu lóng tiếng Anh.
- `english-only.sql` (đổi tên model sang tiếng Anh).
- Âm thanh hệ thống tiếng Trung đã được thay. Bản gốc lưu ở `backups/zh-assets/`.

### 3.14 Nâng cấp lên bản mới của dự án gốc

1. Sao lưu DB (mục 3.17).
2. Gắn tag rollback cho image đang chạy.
3. Tải mã nguồn bản mới về thư mục tạm. Đọc **release notes**, đặc biệt phần thay đổi DB, vì manager-api sẽ tự chạy Liquibase.
4. Áp lần lượt các file trong `patches/`:

```bash
patch -p0 --dry-run < patches/<file>.patch
```

   Nếu báo xung đột thì sửa tay rồi tạo lại patch.
5. Build lại image server và web, khởi động lại, rồi kiểm tra robot.
6. Lỗi thì rollback image và khôi phục DB.

### 3.15 Image Docker và rollback

| Image | Ghi chú |
|---|---|
| `local/xiaozhi-esp32-server:server` | **Đang chạy**, có đủ mọi patch |
| `…:server-pre-asr-filter` | Trước khi thêm bộ lọc câu ảo giác ASR |
| `…:server-pre-claude` | Trước khi thêm provider Claude |
| `…:server-pre-azure-region` | Trước khi thêm chuẩn hóa region Azure |
| `…:server-pre-prompt-vi` | Trước khi sửa khung prompt |
| `…:server-pre-azure` | Trước khi thêm Azure |
| `…:server-pre-asr-lang` | Trước khi thêm `language` cho ASR |
| `…:server-pre-gemini-fix` | Trước khi sửa Gemini |
| `…:server-pre-logs-en` | Trước khi dịch log |
| `…:server-pre-english` | Bản gốc |
| `local/xiaozhi-esp32-server:web-i18n` | **Đang chạy**, console tiếng Anh |
| `local/mcp-endpoint-server:latest` (= `:0f9302f`) | **Đang chạy**, MCP access point, khoảng 200 MB |
| `local/xiaozhi-esp32-server:web-upstream-20261015` | Bản web gốc |
| `ghcr.io/xinnan-tech/xiaozhi-esp32-server:server-base` | Nền: Python và thư viện |

Mỗi image server khoảng 3,1 GB. Có thể xóa bớt các tag cũ khi đã ổn định.

### 3.16 Sao lưu

Thư mục `backups/` (quyền `700`, file DB quyền `600`):

| File | Thời điểm | Nội dung |
|---|---|---|
| `20261019-155234/` | 19/10 | Cấu hình simple mode |
| `pre-english-2026-12-04-0152.sql` | 04/12 01:52 | DB trước khi dịch tiếng Anh |
| `db/before-i18n-20261204-131845.sql` | 04/12 13:18 | Trước khi đổi console |
| `db/before-vi-20261205-063554.sql` | 05/12 06:35 | Trước khi cấu hình tiếng Việt |
| `db/before-groq-20261205-071323.sql` | 05/12 07:13 | Trước khi chuyển sang Groq và thêm Azure |
| `db/before-lang-vi-20261205-143619.sql` | 05/12 14:36 | Trước khi đổi ngôn ngữ agent sang Vietnamese |
| `db/before-prompt-vi-20261205-144748.sql` | 05/12 14:47 | Trước khi thay prompt nhân vật |
| `db/before-azure-switch-20261205-154425.sql` | 05/12 15:44 | Trước khi chuyển TTS sang Azure |
| `db/before-claude-20261205-154931.sql` | 05/12 15:49 | Trước khi thêm Claude và chuyển LLM |
| `db/before-mcp-endpoint-20261206-151217.sql` | 06/12 15:12 | Trước khi bật MCP access point |
| `docker-compose.yml.before-mcp-endpoint-*` | 06/12 | Compose trước khi thêm container MCP |
| `zh-assets/` | 04/12 | Âm thanh hệ thống tiếng Trung gốc |

Ngoài ra: `/home/ubuntu/sky-rooms/deploy/Caddyfile.bak-20261206-*-before-xiaozhi-restore` là Caddyfile trước khi sửa ngày 06/12.

**Chưa có sao lưu tự động.**

### 3.17 Sổ tay vận hành

Chạy tất cả lệnh trong `/home/ubuntu/xiaozhi-server`.

#### Xem log

Mỗi container có log riêng:

| Container | Log có gì |
|---|---|
| `xiaozhi-esp32-server` | **Hội thoại**: robot kết nối, chữ ASR, câu trả lời, tool, lỗi TTS/LLM |
| `xiaozhi-esp32-server-web` | Console, manager-api, OTA và kích hoạt robot |
| `mcp-endpoint-server` | MCP access point: tool nối vào, lời gọi tool |
| `sky-rooms-caddy-1` | Cửa ngõ HTTPS: chứng chỉ, lỗi định tuyến |
| `xiaozhi-esp32-server-db`, `xiaozhi-esp32-server-redis` | Ít khi cần, chỉ khi DB hoặc cache lỗi |

Xem log server theo thời gian thực (nhấn `Ctrl+C` để thoát):

```bash
docker logs -f --tail 100 xiaozhi-esp32-server
```

Chỉ xem các dòng hội thoại, bỏ các dòng kỹ thuật:

```bash
docker logs -f --tail 200 xiaozhi-esp32-server 2>&1 | grep --line-buffered -E "Text:|Ignored ASR|LLM received|Sending audio message: SentenceType.FIRST|Executing tool|TTS failed|ERROR|Client disconnected"
```

Xem log trong một khoảng thời gian gần đây (`30m`, `3h`, `1d`…):

```bash
docker logs --since 3h xiaozhi-esp32-server 2>&1 | grep -E "Text:|Ignored ASR|Sending audio message: SentenceType.FIRST|Executing tool|ERROR"
```

Xem log giữa hai mốc giờ. Mốc giờ trong lệnh tính theo **giờ của VM (UTC)**, tức **giờ Việt Nam trừ 7**; còn giờ in trong từng dòng log là giờ Việt Nam. Ví dụ, muốn xem 9:00–9:35 sáng giờ Việt Nam:

```bash
docker logs --since "2026-12-06T02:00:00" --until "2026-12-06T02:35:00" xiaozhi-esp32-server
```

Lưu log ra file, bỏ dòng có token của robot, để gửi cho người khác:

```bash
docker logs --since 1h xiaozhi-esp32-server 2>&1 | grep -v "conn - Headers" > ~/xiaozhi-log.txt
```

Xem log các container khác, thay tên container:

```bash
docker logs -f --tail 100 xiaozhi-esp32-server-web
```

Log khởi động của `mcp-endpoint-server` in ra **khóa và token**; đừng gửi log thô của container này cho người khác.

#### Đọc một lượt hội thoại trong log

| Dòng log | Nghĩa |
|---|---|
| `conn - Headers: {...}` | Robot mở kết nối mới (dòng này chứa token, đừng chia sẻ) |
| `Received listen message: ... "state":"start"` | Robot bắt đầu nghe |
| `asr.base - Text: ...` | Whisper đã chép xong lời nói |
| `Ignored ASR hallucination: ...` | Câu bị bộ lọc ảo giác bỏ qua, không gửi LLM |
| `LLM received user message: ...` | Câu được gửi cho LLM |
| `Executing tool: <tên>, args: {...}` | LLM gọi tool (của robot, plugin hoặc MCP access point) |
| `Sending audio message: SentenceType.FIRST, <câu>` | Một câu trả lời được gửi xuống robot để phát |
| `TTS succeeded: ..., retried 0 times` | Azure đã đọc xong câu; `retried` > 0 là có lỗi mạng |
| `Sending audio message: SentenceType.LAST` | Hết lượt trả lời |
| `Client disconnected` | Robot đóng kết nối |

Cách đo độ trễ: lấy giờ dòng `Text:` trừ giờ dòng `SentenceType.FIRST` đầu tiên sau đó. Đó là thời gian LLM nghĩ ra câu đầu (thường 2–3 giây). Ví dụ đọc log thật ở [mục 1.7](#17-ví-dụ-thật-lấy-từ-log-server).

#### Lệnh khác

Kiểm tra MCP access point còn sống:

```bash
curl -s https://xiaozhi.pinkgarden.dev/mcp_endpoint/
```

Khởi động lại server Python:

```bash
docker compose restart xiaozhi-esp32-server
```

Xóa cache cấu hình trong Redis (sau khi sửa thẳng DB):

```bash
docker exec xiaozhi-esp32-server-redis sh -c 'for p in "model:*" "agent*" "*config*" "*voice*"; do redis-cli --scan --pattern "$p" | xargs -r redis-cli del; done'
```

Trước khi build lại, gắn tag rollback cho image hiện tại:

```bash
docker tag local/xiaozhi-esp32-server:server local/xiaozhi-esp32-server:server-pre-<ten>
```

Build lại image server sau khi sửa mã nguồn và khởi động lại:

```bash
docker build -q -f src/Dockerfile-server -t local/xiaozhi-esp32-server:server src && docker compose up -d xiaozhi-esp32-server
```

Rollback về một tag cũ:

```bash
docker tag local/xiaozhi-esp32-server:server-pre-azure local/xiaozhi-esp32-server:server && docker compose up -d xiaozhi-esp32-server
```

Sao lưu DB:

```bash
docker exec xiaozhi-esp32-server-db sh -c 'mysqldump -uroot -p"$MYSQL_ROOT_PASSWORD" xiaozhi_esp32_server' > backups/db/manual-$(date +%Y%m%d-%H%M%S).sql && chmod 600 backups/db/*.sql
```

Khôi phục DB:

```bash
docker exec -i xiaozhi-esp32-server-db sh -c 'mysql -uroot -p"$MYSQL_ROOT_PASSWORD" xiaozhi_esp32_server' < backups/db/<file>.sql
```

**Đọc log khi robot chậm.** Mỗi lượt có các dòng theo thứ tự:
1. `Received listen`
2. `file path: …wav` (nói xong)
3. `Text: …` (ASR)
4. `LLM received user message`
5. `TTS …`
6. `Sending audio message: FIRST`

Khoảng cách thời gian lớn nhất giữa các dòng chính là chỗ chậm.

### 3.18 Bảo mật

- **Mở ra Internet:** chỉ cổng 80/443 của Caddy.
- **Robot ↔ server:**
  - luôn mã hóa TLS;
  - WebSocket yêu cầu token (`server.auth.enabled=true`);
  - robot lạ chưa kích hoạt chỉ nhận được mã 6 số, không trò chuyện được.
- **Server ↔ manager-api:** dùng `server.secret`, chỉ đi trong mạng Docker nội bộ.
- **Console:**
  - đã tắt đăng ký tài khoản mới;
  - có HSTS và `noindex`.
- **Nơi chứa bí mật:**
  - `.env` và `docker-compose.yml`: mật khẩu MySQL/Redis;
  - `data/.config.yaml`: secret;
  - `ai_model_config.config_json`: API key AI;
  - `ai_agent_plugin_mapping`: key QWeather;
  - `sys_params`: khóa ký, và `server.mcp_endpoint` chứa khóa của MCP access point;
  - `mcp-endpoint/data/.mcp-endpoint-server.cfg`: khóa MCP access point (chủ root, quyền 600).
- **MCP access point:** ai có địa chỉ `…/mcp_endpoint/mcp/?token=…` của một agent đều nối được tool vào agent đó. Nếu lộ, đổi khóa bằng cách xóa dòng `key` trong file cfg, restart container (khóa mới tự sinh), rồi cập nhật lại `server.mcp_endpoint` và tất cả tool đang nối.
- **File backup SQL chứa toàn bộ API key.** Đừng chia sẻ.
- Log server đang **ghi nguyên header kết nối của robot, gồm cả token**. Chỉ người có quyền vào VM mới đọc được log, nhưng không nên gửi log thô cho người khác.

### 3.19 Vấn đề đã biết và việc còn mở

| # | Vấn đề | Nguyên nhân / hướng xử lý |
|---|---|---|
| 1 | ~~Robot trả lời bằng tiếng Anh dù prompt yêu cầu tiếng Việt~~ **Đã sửa 05/12** | Khung `agent-base-prompt.txt` bắt buộc trả lời bằng `{{language}}`. Biến này lấy từ ngôn ngữ TTS của agent, khi đó đang là *English*. Đã đổi `ai_agent.tts_language` / `language` sang `Vietnamese`, `lang_code` sang `vi_VN`, rồi xóa cache Redis. Backup: `backups/db/before-lang-vi-20261205-143619.sql`. **Lưu ý:** khi đổi giọng trong console, phải giữ ô Language là *Vietnamese* |
| 1b | ~~Vẫn chèn tiếng Anh ("Hellooo~", "No way, for real?", "Goodbye")~~ **Đã sửa 05/12** | Có hai nguồn. (a) Prompt nhân vật mẫu bảo LLM dùng câu lóng tiếng Anh, đã thay bằng prompt tiếng Việt. (b) Khung prompt chung có câu mẫu tiếng Anh, đã sửa bằng `server-prompt-vi.patch`. Thử lại: "Cảm ơn nha" → "Có gì đâu, cần gì cứ gọi mình nha." |
| 1c | ~~Groq free tier giới hạn 8.000 token/phút~~ **Không còn ảnh hưởng LLM** | Từ 05/12, LLM chuyển sang Claude Haiku 5.5 qua vilao.ai. Groq chỉ còn làm ASR (Whisper), có hạn mức riêng |
| 1d | LLM đi qua **gateway bên thứ ba** `api.vilao.ai` | Prompt, lịch sử chat và kết quả tool đi qua dịch vụ trung gian này trước khi tới Claude. Muốn gọi thẳng Anthropic thì dán Anthropic API key vào model `LLM_ClaudeLLM` (provider `claude`) và chọn nó cho agent |
| 2 | ~~TTS Edge tiếng Việt chậm, hay lỗi~~ **Đã sửa 05/12** | Đã chuyển sang Azure AI Speech: Free F0, region `eastus`, giọng HoaiMy. Provider tự chuẩn hóa tên region gõ kiểu "East US" thành `eastus` |
| 3 | Whisper "nghe ra" câu không ai nói, ví dụ *"Cảm ơn các bạn đã theo dõi và hẹn gặp lại"*, khiến robot tưởng người dùng chào tạm biệt và tự tắt | **Đã giảm (05/12):** server bỏ qua các câu ảo giác quen thuộc (lời chào cuối video YouTube, "đăng ký kênh", "Ghiền Mì Gõ", "thanks for watching"…) trước khi gửi cho LLM. Danh sách nằm ở `core/utils/asr_hallucination.py`; log ghi `Ignored ASR hallucination`. Patch: `patches/server-asr-hallucination-filter.patch`. Câu ảo giác mới thì cần thêm tay vào danh sách |
| 3b | Whisper đôi khi nghe nhầm câu thật, ví dụ *"Mà công mã tấn công cùng lúc 6 vùng…"* | Bộ lọc ở lỗi 3 không bắt được loại này. Hướng xử lý: nói gần mic hơn, giảm tiếng ồn; hoặc thử ASR khác cho tiếng Việt (Azure Speech-to-Text) |
| 4 | Thành phố mặc định của plugin thời tiết là 广州 | Đổi trong cấu hình plugin của agent |
| 5 | LLM đôi khi vẫn chèn emoji | Thêm bộ lọc emoji trước TTS |
| 6 | Plugin tin tức dùng nguồn Trung Quốc | Robot đã có tool VnExpress, có thể tắt newsnow |
| 7 | Chưa có sao lưu DB tự động | Thêm cron `mysqldump` hằng ngày, giữ 7 bản |
| 8 | Các image rollback chiếm khoảng 15 GB | Xóa tag cũ khi đã ổn định |
| 9 | Log có ghi token của robot | Có thể vá để che header `authorization` khi ghi log |
| 10 | Robot kết nối rồi ngắt liên tục (ví dụ 7 lần trong 25 giây lúc 23:02 ngày 05/12) | Log ghi `Client disconnected` khoảng 1 s sau `listen start`, nghĩa là **robot** đóng kết nối, server không lỗi. Thường do bấm nút hoặc gọi wake word liên tục. Nếu không làm gì mà vẫn xảy ra thì cần xem log serial của robot |
| 11 | Câu trả lời đầu tiên của phiên mất khoảng 6 s ở LLM | Các lượt sau khoảng 3 s. Nghi do gateway vilao.ai và prompt dài (khoảng 8.000 ký tự + tool). Hướng xử lý: đo thêm vài phiên; rút gọn prompt hoặc tắt plugin không dùng; hoặc gọi thẳng Anthropic qua `LLM_ClaudeLLM` |
| 12 | ~~Caddyfile trên đĩa thiếu các khối xiaozhi~~ **Đã sửa 06/12** | Xem lưu ý ở [mục 3.4](#34-mạng-tên-miền-caddy). Khi sky-rooms deploy lại cần kiểm tra |
| 13 | Log khởi động của `mcp-endpoint-server` in ra khóa và token | Hành vi của bản gốc. Chỉ người vào được VM mới đọc được; đừng gửi log thô |
| 14 | Chưa thử tool MCP thật qua access point | Hạ tầng đã kiểm tra (Caddy, health check, manager-api trả địa chỉ `wss://…/call/` cho agent). Cần chạy thử `mcp-calculator` từ laptop như hướng dẫn ở mục 3.10 |

---

## Phụ lục · Thuật ngữ

| Thuật ngữ | Giải thích |
|---|---|
| **ESP32-S3** | Vi điều khiển có Wi-Fi/Bluetooth của Espressif; "bộ não" phần cứng của robot |
| **Vi điều khiển (MCU)** | Máy tính tí hon trong một chip, chạy một chương trình duy nhất |
| **Firmware** | Chương trình nạp trong chip (ở đây là `ostb-xiaozhi-3st` 2.4.2.1) |
| **ESP-IDF** | Bộ công cụ chính thức để viết và build firmware cho chip Espressif |
| **FreeRTOS** | Hệ điều hành thời gian thực tí hon, chạy nhiều task song song trên chip |
| **Flash / PSRAM / SRAM** | Bộ nhớ lưu trữ / RAM phụ gắn ngoài / RAM trong chip |
| **Phân vùng (partition)** | Một vùng trong flash có mục đích riêng (firmware, cài đặt, assets…) |
| **Bootloader** | Chương trình mồi, chạy đầu tiên để nạp firmware |
| **NVS** | Non-Volatile Storage: vùng lưu cài đặt, không mất khi tắt điện |
| **GPIO** | Chân vào/ra đa dụng của chip |
| **I2S / I2C / SPI / UART** | Các chuẩn nối dây giữa chip và linh kiện (âm thanh / lệnh / tốc độ cao / nối tiếp) |
| **LVGL** | Thư viện vẽ giao diện đồ họa cho màn hình nhỏ |
| **OTA** | Over-The-Air: cập nhật firmware và nhận cấu hình qua mạng |
| **PCM** | Âm thanh dạng số chưa nén |
| **Opus** | Codec nén giọng nói độ trễ thấp |
| **AFE / AEC / NS** | Bộ xử lý âm thanh đầu vào / khử tiếng vọng / lọc ồn |
| **WakeNet** | Mô hình nhận từ đánh thức chạy trên chip ESP32 |
| **WebSocket / WSS** | Kết nối hai chiều giữ mở liên tục; WSS là bản mã hóa |
| **VAD** | Voice Activity Detection: phát hiện có người đang nói |
| **ASR / STT** | Chuyển giọng nói thành chữ |
| **LLM / SLM** | Mô hình ngôn ngữ lớn / LLM phụ cho việc nền |
| **TTS** | Chuyển chữ thành giọng nói |
| **SSML** | Ngôn ngữ đánh dấu điều khiển giọng đọc (tốc độ, cao độ) |
| **Tool / function calling** | LLM yêu cầu chạy một hàm rồi dùng kết quả để trả lời |
| **MCP** | Model Context Protocol: chuẩn khai báo và gọi tool (JSON-RPC 2.0) |
| **Agent** | Một "nhân cách" cấu hình trong console (prompt, AI, giọng, plugin) |
| **Provider** | Một module Python kết nối tới một nhà cung cấp AI cụ thể |
| **manager-api / manager-web** | Backend Java / giao diện web quản trị |
| **Caddy** | Web server tự cấp HTTPS, làm cửa ngõ cho các dịch vụ |
| **Docker / container / image** | Công nghệ đóng gói phần mềm; image là "khuôn", container là bản đang chạy |
| **Redis** | Bộ nhớ đệm tốc độ cao |
| **Liquibase** | Công cụ tự tạo và nâng cấp cấu trúc bảng DB |
| **Groq** | Nhà cung cấp chạy AI trên chip LPU, rất nhanh, API tương thích OpenAI |
| **Azure AI Speech** | Dịch vụ giọng nói chính thức của Microsoft; gói F0 miễn phí, S0 trả phí |
