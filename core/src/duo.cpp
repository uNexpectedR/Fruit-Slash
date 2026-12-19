#include "duo.hpp"
#include "game.hpp"
#include "view.hpp"
#include "record.h"
#include <cstring>
#include <fcntl.h>
#include <unistd.h>
#include <chrono>
#include <cctype>

using nlohmann::json;

namespace peer_swarm {

namespace {

constexpr char kMagic[4] = {'P', 'S', '2', 'P'};
constexpr uint8_t kJoin = 1;
constexpr uint8_t kHello = 2;
constexpr uint8_t kInput = 3;
constexpr uint8_t kAuth = 4;
constexpr uint8_t kBye = 5;
constexpr const char* kAlpha = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
constexpr int kAuthHeartbeatMs = 500;
constexpr int kRetryMs = 400;

void wr16(unsigned char* p, uint16_t v) { p[0] = (unsigned char)(v & 255); p[1] = (unsigned char)((v >> 8) & 255); }
void wr32(unsigned char* p, uint32_t v) {
    wr16(p, (uint16_t)(v & 0xffff));
    wr16(p + 2, (uint16_t)((v >> 16) & 0xffff));
}
uint16_t rd16(const unsigned char* p) { return (uint16_t)p[0] | ((uint16_t)p[1] << 8); }
uint32_t rd32(const unsigned char* p) { return (uint32_t)rd16(p) | ((uint32_t)rd16(p + 2) << 16); }

bool magicOk(const unsigned char* p, int n) {
    return n >= 5 && p[0] == kMagic[0] && p[1] == kMagic[1] && p[2] == kMagic[2] && p[3] == kMagic[3];
}

std::string randomBytesHex(int n) {
    std::vector<unsigned char> b((size_t)n);
    int fd = open("/dev/urandom", O_RDONLY);
    if (fd >= 0) {
        ssize_t got = read(fd, b.data(), (size_t)n);
        close(fd);
        if (got == n) return gk::toHex(b.data(), n);
    }
    return std::string((size_t)n * 2, 'b');
}

bool looksLikeIp(const std::string& s) {
    return s.find('.') != std::string::npos || s.find(':') != std::string::npos;
}

}

std::string parseRoomCode(const std::string& raw) {
    if (looksLikeIp(raw)) return {};
    std::string out;
    out.reserve(4);
    for (unsigned char c : raw) {
        if (std::isspace(c)) continue;
        char u = (char)std::toupper(c);
        if (u == '0') u = 'O';
        if (u == '1') u = 'I';
        if (std::strchr(kAlpha, u) || u == 'O' || u == 'I') {
            if (u == 'O') u = 'A';
            if (u == 'I') u = 'L';
            if (std::strchr(kAlpha, u)) out.push_back(u);
        }
        if (out.size() == 4) break;
    }
    return out.size() == 4 ? out : std::string();
}

std::string makeRoomCode() {
    unsigned char b[4];
    int fd = open("/dev/urandom", O_RDONLY);
    if (fd >= 0) {
        ssize_t n = read(fd, b, 4);
        close(fd);
        if (n == 4) {
            std::string s(4, 'A');
            const int nAlpha = (int)std::strlen(kAlpha);
            for (int i = 0; i < 4; i++) s[i] = kAlpha[b[i] % nAlpha];
            return s;
        }
    }
    return "PARK";
}

std::string duoTopic(const std::string& room) {
    return "/peer-swarm/1/duo/" + room + "/bin";
}

DuoRoom::DuoRoom(std::function<std::unique_ptr<gk::ScoreTransport>()> makeNet)
    : makeNet_(std::move(makeNet)) {}

DuoRoom::~DuoRoom() { stop(); }

int64_t DuoRoom::nowMs() const {
    return std::chrono::duration_cast<std::chrono::milliseconds>(
               std::chrono::steady_clock::now().time_since_epoch())
        .count();
}

void DuoRoom::queueBytes(const unsigned char* p, int n) {
    if (!p || n <= 0) return;
    std::lock_guard<std::mutex> lock(netMu_);
    pendingOut_.assign(p, p + n);
    haveOut_ = true;
}

void DuoRoom::startNet() {
    stop_ = false;
    netUp_ = false;
    netStatus_ = "starting";
    netText_ = "starting Delivery";
    inbox_.clear();
    haveOut_ = false;
    pendingOut_.clear();
    if (!makeNet_) return;
    net_ = makeNet_();
    if (!net_) return;
    worker_ = std::thread([this] { run(); });
}

void DuoRoom::run() {
    bool up = false;
    while (!stop_) {
        std::string status;
        if (!up && net_) {
            up = net_->up(topic_, [this](const std::string&, std::vector<unsigned char> bytes) {
                std::lock_guard<std::mutex> lock(netMu_);
                if (stop_) return;
                if (inbox_.size() < 64) inbox_.push_back(std::move(bytes));
            }, status);
        }
        {
            std::lock_guard<std::mutex> lock(netMu_);
            netUp_ = up;
            if (!status.empty()) netStatus_ = status;
            if (net_) {
                const json h = net_->health();
                netText_ = h.value("text", netStatus_);
            } else {
                netText_ = netStatus_.empty() ? "no Delivery" : netStatus_;
            }
        }
        std::vector<unsigned char> out;
        {
            std::lock_guard<std::mutex> lock(netMu_);
            if (haveOut_) {
                out = pendingOut_;
                haveOut_ = false;
            }
        }
        if (up && !out.empty() && net_) {
            std::string why;
            net_->send(topic_, out, why);
        }
        std::this_thread::sleep_for(std::chrono::milliseconds(80));
    }
}

void DuoRoom::stop() {
    sendBye();
    stop_ = true;
    if (worker_.joinable()) worker_.join();
    net_.reset();
    hosting_ = false;
    joined_ = false;
    helloed_ = false;
    peerReady_ = false;
    room_.clear();
    topic_.clear();
    histN_ = 0;
    authTick_ = -1;
    lastSentIn0_ = -1;
    lastSentIn1_ = -1;
    {
        std::lock_guard<std::mutex> lock(netMu_);
        inbox_.clear();
        haveOut_ = false;
        pendingOut_.clear();
        netUp_ = false;
        netStatus_.clear();
        netText_.clear();
    }
}

void DuoRoom::startSim() {
    rng_.seed(seedHex_);
    auth_.reset(&rng_);
    auth_.beginDuo(mapId_);
    pred_ = auth_;
    lastHostIn_ = packInput(kDirStill, false, 0, 0);
    lastGuestIn_ = packInput(kDirStill, false, 0, 128);
    liveIn_ = seat_ == 0 ? lastHostIn_ : lastGuestIn_;
    histN_ = 0;
    authTick_ = -1;
    lastSentIn0_ = -1;
    lastSentIn1_ = -1;
}

nlohmann::json DuoRoom::host(const nlohmann::json& bind) {
    stop();
    if (bind.contains("room") && bind["room"].is_string()) room_ = parseRoomCode(bind["room"].get<std::string>());
    if (room_.empty()) room_ = makeRoomCode();
    topic_ = duoTopic(room_);
    hosting_ = true;
    seat_ = 0;
    mapId_ = kMapPark;
    seedHex_ = randomBytesHex(32);
    peerReady_ = false;
    startSim();
    startNet();
    if (!net_) {
        stop();
        return json{{"ok", false}, {"error", "no Delivery"}};
    }
    return json{{"ok", true}, {"hosting", true}, {"room", room_}, {"topic", topic_}, {"map", "park"}, {"seed", seedHex_}, {"waiting", true}};
}

nlohmann::json DuoRoom::join(const nlohmann::json& addr) {
    stop();
    std::string raw;
    if (addr.contains("room") && addr["room"].is_string()) raw = addr["room"].get<std::string>();
    else if (addr.contains("host") && addr["host"].is_string()) raw = addr["host"].get<std::string>();
    else if (addr.contains("code") && addr["code"].is_string()) raw = addr["code"].get<std::string>();
    if (looksLikeIp(raw)) {
        return json{{"ok", false}, {"error", "type the 4-letter room code from Host duo"}};
    }
    room_ = parseRoomCode(raw);
    if (room_.empty()) return json{{"ok", false}, {"error", "need a 4-letter room code"}};
    topic_ = duoTopic(room_);
    hosting_ = false;
    joined_ = true;
    helloed_ = false;
    peerReady_ = false;
    seat_ = 1;
    startNet();
    if (!net_) {
        stop();
        return json{{"ok", false}, {"error", "no Delivery"}};
    }
    lastJoinMs_ = 0;
    sendJoin();
    return json{{"ok", true}, {"joining", true}, {"room", room_}, {"topic", topic_}, {"waiting", true}};
}

void DuoRoom::sendJoin() {
    unsigned char b[5];
    std::memcpy(b, kMagic, 4);
    b[4] = kJoin;
    queueBytes(b, 5);
    lastJoinMs_ = nowMs();
}

void DuoRoom::sendHello() {
    unsigned char b[5 + 1 + 32];
    std::memcpy(b, kMagic, 4);
    b[4] = kHello;
    b[5] = (unsigned char)mapId_;
    unsigned char seed[32];
    if (!gk::hex32(seedHex_, seed)) return;
    std::memcpy(b + 6, seed, 32);
    queueBytes(b, (int)sizeof b);
    lastHelloMs_ = nowMs();
}

void DuoRoom::sendInput(int packed) {
    unsigned char b[7];
    std::memcpy(b, kMagic, 4);
    b[4] = kInput;
    wr16(b + 5, (uint16_t)packed);
    queueBytes(b, 7);
}

void DuoRoom::sendAuth() {
    unsigned char b[5 + 4 + 1 + kHist * 4];
    std::memcpy(b, kMagic, 4);
    b[4] = kAuth;
    wr32(b + 5, (uint32_t)authTick_);
    b[9] = (unsigned char)histN_;
    int o = 10;
    for (int i = 0; i < histN_; i++) {
        wr16(b + o, hist0_[i]);
        wr16(b + o + 2, hist1_[i]);
        o += 4;
    }
    queueBytes(b, o);
    lastAuthMs_ = nowMs();
}

void DuoRoom::sendBye() {
    if (!net_ || topic_.empty()) return;
    unsigned char b[5];
    std::memcpy(b, kMagic, 4);
    b[4] = kBye;
    queueBytes(b, 5);
}

void DuoRoom::applyAuth(int tick, const uint16_t* in0, const uint16_t* in1, int nHist) {
    if (nHist < 1) return;
    const int first = tick - (nHist - 1);
    if (authTick_ + 1 < first) {
        const int a = (int)in0[0];
        const int b = (int)in1[0];
        while (authTick_ + 1 < first) {
            auth_.tick2(unpackDir(a), unpackDash(a), unpackPick(a), unpackAim(a),
                        unpackDir(b), unpackDash(b), unpackPick(b), unpackAim(b));
            lastHostIn_ = a;
            lastGuestIn_ = b;
            authTick_ = (int)auth_.t - 1;
        }
    }
    for (int i = 0; i < nHist; i++) {
        const int t = first + i;
        if (t <= authTick_) continue;
        if (t != authTick_ + 1) continue;
        const int a = (int)in0[i];
        const int b = (int)in1[i];
        auth_.tick2(unpackDir(a), unpackDash(a), unpackPick(a), unpackAim(a),
                    unpackDir(b), unpackDash(b), unpackPick(b), unpackAim(b));
        lastHostIn_ = a;
        lastGuestIn_ = b;
        authTick_ = t;
    }
}

void DuoRoom::drainInbox() {
    std::deque<std::vector<unsigned char>> got;
    {
        std::lock_guard<std::mutex> lock(netMu_);
        got.swap(inbox_);
    }
    for (const auto& b : got) {
        if (!b.empty()) handlePacket(b.data(), (int)b.size());
    }
}

void DuoRoom::handlePacket(const unsigned char* buf, int got) {
    if (!magicOk(buf, got)) return;
    const uint8_t kind = buf[4];
    if (hosting_) {
        if (kind == kJoin) {
            peerReady_ = true;
            sendHello();
        } else if (kind == kInput && got >= 7) {
            lastGuestIn_ = (int)rd16(buf + 5);
            if (lastGuestIn_ < 0 || lastGuestIn_ > kInputMax) lastGuestIn_ = packInput(kDirStill, false, 0, 128);
        } else if (kind == kBye) {
            auth_.dead = true;
        }
    } else {
        if (kind == kHello && got >= 38) {
            mapId_ = (int)buf[5];
            seedHex_ = gk::toHex(buf + 6, 32);
            if (!helloed_) {
                startSim();
                helloed_ = true;
                peerReady_ = true;
            }
        } else if (kind == kAuth && got >= 10) {
            const int tick = (int)rd32(buf + 5);
            const int nHist = (int)buf[9];
            if (nHist < 1 || nHist > kHist) return;
            if (got < 10 + nHist * 4) return;
            uint16_t in0[kHist], in1[kHist];
            int o = 10;
            for (int i = 0; i < nHist; i++) {
                in0[i] = rd16(buf + o);
                in1[i] = rd16(buf + o + 2);
                o += 4;
            }
            applyAuth(tick, in0, in1, nHist);
        } else if (kind == kBye) {
            auth_.dead = true;
        }
    }
}

nlohmann::json DuoRoom::picture(const nlohmann::json& input, bool predict) {
    const int64_t w = jsonNum(input, "w", 960);
    const int64_t h = jsonNum(input, "h", 640);
    const int64_t ww = w > 0 ? w : 960;
    const int64_t hh = h > 0 ? h : 640;
    const Sim& src = predict ? pred_ : auth_;
    const Node& cam = seat_ == 0 ? src.me : src.mate;
    json out;
    fillPicture(src, cam, ww, hh, out);
    const bool waiting = hosting_ ? !peerReady_ : !helloed_;
    out["waiting"] = waiting;
    out["hosting"] = hosting_;
    out["seat"] = seat_;
    out["map"] = "park";
    out["room"] = room_;
    out["seed"] = seedHex_;
    out["endless"] = true;
    out["why"] = src.dead ? "hit" : "";
    std::string net;
    {
        std::lock_guard<std::mutex> lock(netMu_);
        out["netUp"] = netUp_;
        net = netText_;
    }
    out["net"] = net;
    return out;
}

nlohmann::json DuoRoom::frame(const nlohmann::json& input) {
    if (!net_ && topic_.empty()) return json{{"ok", false}, {"error", "no room"}};
    drainInbox();
    liveIn_ = packFromView(input, lastAim_);
    const int64_t now = nowMs();
    if (hosting_) {
        if (!peerReady_) {
            return picture(input, false);
        }
        if (now - lastHelloMs_ >= kRetryMs) sendHello();
        const int in0 = liveIn_;
        const int in1 = lastGuestIn_;
        auth_.tick2(unpackDir(in0), unpackDash(in0), unpackPick(in0), unpackAim(in0),
                    unpackDir(in1), unpackDash(in1), unpackPick(in1), unpackAim(in1));
        lastHostIn_ = in0;
        authTick_ = (int)auth_.t - 1;
        if (histN_ < kHist) {
            hist0_[histN_] = (uint16_t)in0;
            hist1_[histN_] = (uint16_t)in1;
            histN_++;
        } else {
            for (int i = 1; i < kHist; i++) {
                hist0_[i - 1] = hist0_[i];
                hist1_[i - 1] = hist1_[i];
            }
            hist0_[kHist - 1] = (uint16_t)in0;
            hist1_[kHist - 1] = (uint16_t)in1;
        }
        const bool changed = in0 != lastSentIn0_ || in1 != lastSentIn1_;
        if (changed || now - lastAuthMs_ >= kAuthHeartbeatMs) {
            lastSentIn0_ = in0;
            lastSentIn1_ = in1;
            sendAuth();
        }
        pred_ = auth_;
        return picture(input, false);
    }
    if (!helloed_) {
        if (now - lastJoinMs_ >= kRetryMs) sendJoin();
        json out{{"ok", true}, {"waiting", true}, {"joining", true}, {"duo", true}, {"tick", 0}, {"room", room_}};
        std::lock_guard<std::mutex> lock(netMu_);
        out["netUp"] = netUp_;
        out["net"] = netText_;
        return out;
    }
    if (liveIn_ != lastSentIn1_ || now - lastAuthMs_ >= kAuthHeartbeatMs) {
        lastSentIn1_ = liveIn_;
        lastAuthMs_ = now;
        sendInput(liveIn_);
    }
    pred_ = auth_;
    pred_.tick2(unpackDir(lastHostIn_), unpackDash(lastHostIn_), unpackPick(lastHostIn_), unpackAim(lastHostIn_),
                unpackDir(liveIn_), unpackDash(liveIn_), unpackPick(liveIn_), unpackAim(liveIn_));
    return picture(input, true);
}

}
