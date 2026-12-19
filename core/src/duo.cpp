#include "duo.hpp"
#include "game.hpp"
#include "view.hpp"
#include "record.h"
#include <cstring>
#include <fcntl.h>
#include <unistd.h>
#include <sys/socket.h>
#include <netinet/in.h>
#include <arpa/inet.h>
#include <cstdio>

using nlohmann::json;

namespace peer_swarm {

namespace {

constexpr char kMagic[4] = {'P', 'S', '2', 'P'};
constexpr uint8_t kJoin = 1;
constexpr uint8_t kHello = 2;
constexpr uint8_t kInput = 3;
constexpr uint8_t kAuth = 4;
constexpr uint8_t kBye = 5;
constexpr int kPort = 17420;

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

std::string randomSeed() {
    unsigned char b[32];
    int fd = open("/dev/urandom", O_RDONLY);
    if (fd >= 0) {
        ssize_t n = read(fd, b, 32);
        close(fd);
        if (n == 32) return gk::toHex(b, 32);
    }
    return std::string(64, 'b');
}

int parsePort(const json& j, const char* k, int fb) {
    if (!j.contains(k)) return fb;
    if (j[k].is_number_integer()) return (int)j[k].get<int64_t>();
    if (j[k].is_string()) {
        try { return std::stoi(j[k].get<std::string>()); } catch (...) { return fb; }
    }
    return fb;
}

}

DuoRoom::DuoRoom() = default;

DuoRoom::~DuoRoom() { stop(); }

void DuoRoom::closeSock() {
    if (sock_ >= 0) { ::close(sock_); sock_ = -1; }
}

void DuoRoom::stop() {
    if (sock_ >= 0 && peerPort_ != 0) {
        unsigned char b[5];
        std::memcpy(b, kMagic, 4);
        b[4] = kBye;
        sendToPeer(b, 5);
    }
    closeSock();
    hosting_ = false;
    joined_ = false;
    helloed_ = false;
    peerIp_ = 0;
    peerPort_ = 0;
    histN_ = 0;
    authTick_ = -1;
}

void DuoRoom::sendToPeer(const unsigned char* p, int n) {
    if (sock_ < 0 || peerPort_ == 0 || n <= 0) return;
    sockaddr_in a{};
    a.sin_family = AF_INET;
    a.sin_addr.s_addr = peerIp_;
    a.sin_port = htons(peerPort_);
    sendto(sock_, p, (size_t)n, 0, (sockaddr*)&a, sizeof a);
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
}

nlohmann::json DuoRoom::host(const nlohmann::json& bind) {
    stop();
    int port = parsePort(bind, "port", kPort);
    if (port < 1 || port > 65535) port = kPort;
    sock_ = socket(AF_INET, SOCK_DGRAM, 0);
    if (sock_ < 0) return json{{"ok", false}, {"error", "socket"}};
    int yes = 1;
    setsockopt(sock_, SOL_SOCKET, SO_REUSEADDR, &yes, sizeof yes);
    int flags = fcntl(sock_, F_GETFL, 0);
    fcntl(sock_, F_SETFL, flags | O_NONBLOCK);
    sockaddr_in a{};
    a.sin_family = AF_INET;
    a.sin_addr.s_addr = htonl(INADDR_ANY);
    a.sin_port = htons((uint16_t)port);
    if (::bind(sock_, (sockaddr*)&a, sizeof a) != 0) {
        closeSock();
        return json{{"ok", false}, {"error", "bind"}};
    }
    hosting_ = true;
    seat_ = 0;
    mapId_ = kMapPark;
    seedHex_ = randomSeed();
    startSim();
    return json{{"ok", true}, {"hosting", true}, {"port", port}, {"map", "park"}, {"seed", seedHex_}, {"waiting", true}};
}

nlohmann::json DuoRoom::join(const nlohmann::json& addr) {
    stop();
    std::string host = "127.0.0.1";
    if (addr.contains("host") && addr["host"].is_string()) host = addr["host"].get<std::string>();
    int port = parsePort(addr, "port", kPort);
    if (port < 1 || port > 65535) port = kPort;
    sock_ = socket(AF_INET, SOCK_DGRAM, 0);
    if (sock_ < 0) return json{{"ok", false}, {"error", "socket"}};
    int flags = fcntl(sock_, F_GETFL, 0);
    fcntl(sock_, F_SETFL, flags | O_NONBLOCK);
    sockaddr_in local{};
    local.sin_family = AF_INET;
    local.sin_addr.s_addr = htonl(INADDR_ANY);
    local.sin_port = 0;
    if (::bind(sock_, (sockaddr*)&local, sizeof local) != 0) {
        closeSock();
        return json{{"ok", false}, {"error", "bind"}};
    }
    in_addr ip{};
    if (inet_aton(host.c_str(), &ip) == 0) {
        closeSock();
        return json{{"ok", false}, {"error", "host"}};
    }
    peerIp_ = ip.s_addr;
    peerPort_ = (uint16_t)port;
    hosting_ = false;
    joined_ = true;
    helloed_ = false;
    seat_ = 1;
    sendJoin();
    return json{{"ok", true}, {"joining", true}, {"host", host}, {"port", port}, {"waiting", true}};
}

void DuoRoom::sendJoin() {
    unsigned char b[5];
    std::memcpy(b, kMagic, 4);
    b[4] = kJoin;
    sendToPeer(b, 5);
}

void DuoRoom::sendHello() {
    unsigned char b[5 + 1 + 32];
    std::memcpy(b, kMagic, 4);
    b[4] = kHello;
    b[5] = (unsigned char)mapId_;
    unsigned char seed[32];
    if (!gk::hex32(seedHex_, seed)) return;
    std::memcpy(b + 6, seed, 32);
    sendToPeer(b, (int)sizeof b);
}

void DuoRoom::sendInput(int packed) {
    unsigned char b[7];
    std::memcpy(b, kMagic, 4);
    b[4] = kInput;
    wr16(b + 5, (uint16_t)packed);
    sendToPeer(b, 7);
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
    sendToPeer(b, o);
}

void DuoRoom::applyAuth(int tick, const uint16_t* in0, const uint16_t* in1, int nHist) {
    if (nHist < 1) return;
    const int first = tick - (nHist - 1);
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

void DuoRoom::pumpRecv() {
    if (sock_ < 0) return;
    unsigned char buf[256];
    sockaddr_in from{};
    socklen_t fl = sizeof from;
    for (int n = 0; n < 32; n++) {
        const ssize_t got = recvfrom(sock_, buf, sizeof buf, 0, (sockaddr*)&from, &fl);
        if (got <= 0) break;
        if (!magicOk(buf, (int)got)) continue;
        const uint8_t kind = buf[4];
        if (hosting_) {
            if (kind == kJoin) {
                peerIp_ = from.sin_addr.s_addr;
                peerPort_ = ntohs(from.sin_port);
                sendHello();
            } else if (kind == kInput && got >= 7) {
                lastGuestIn_ = (int)rd16(buf + 5);
                if (lastGuestIn_ < 0 || lastGuestIn_ > kInputMax) lastGuestIn_ = packInput(kDirStill, false, 0, 128);
            } else if (kind == kBye) {
                auth_.dead = true;
            }
        } else {
            if (kind == kHello && got >= 38) {
                peerIp_ = from.sin_addr.s_addr;
                peerPort_ = ntohs(from.sin_port);
                mapId_ = (int)buf[5];
                seedHex_ = gk::toHex(buf + 6, 32);
                if (!helloed_) {
                    startSim();
                    helloed_ = true;
                }
            } else if (kind == kAuth && got >= 10) {
                const int tick = (int)rd32(buf + 5);
                const int nHist = (int)buf[9];
                if (nHist < 1 || nHist > kHist) continue;
                if (got < 10 + nHist * 4) continue;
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
    out["waiting"] = hosting_ && peerPort_ == 0;
    out["hosting"] = hosting_;
    out["seat"] = seat_;
    out["map"] = "park";
    out["seed"] = seedHex_;
    out["endless"] = true;
    out["why"] = src.dead ? "hit" : "";
    return out;
}

nlohmann::json DuoRoom::frame(const nlohmann::json& input) {
    if (sock_ < 0) return json{{"ok", false}, {"error", "no room"}};
    pumpRecv();
    liveIn_ = packFromView(input, lastAim_);
    if (hosting_) {
        if (peerPort_ == 0) {
            return picture(input, false);
        }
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
        sendAuth();
        pred_ = auth_;
        return picture(input, false);
    }
    if (!helloed_) {
        sendJoin();
        json out{{"ok", true}, {"waiting", true}, {"joining", true}, {"duo", true}, {"tick", 0}};
        return out;
    }
    sendInput(liveIn_);
    pred_ = auth_;
    pred_.tick2(unpackDir(lastHostIn_), unpackDash(lastHostIn_), unpackPick(lastHostIn_), unpackAim(lastHostIn_),
                unpackDir(liveIn_), unpackDash(liveIn_), unpackPick(liveIn_), unpackAim(liveIn_));
    return picture(input, true);
}

}
