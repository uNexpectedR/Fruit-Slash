#pragma once
#include "sim.hpp"
#include "board.h"
#include <nlohmann/json.hpp>
#include <atomic>
#include <cstdint>
#include <deque>
#include <functional>
#include <memory>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

namespace peer_swarm {

// Four-letter room, no 0/O/1/I. Topic is /peer-swarm/1/duo/<ROOM>/bin (Arcade lobby shape).
std::string makeRoomCode();
std::string parseRoomCode(const std::string& raw);
std::string duoTopic(const std::string& room);

// Two-player practice on one park map. Handshake shares map id + seed once; after that
// only packed move/aim/fire inputs, on change plus a slow heartbeat. Host steps both.
// Guest predicts locally from the last host input. Same ScoreTransport as the Arcade
// lobby (Logos Delivery in Basecamp, loopback in tests) — not localhost UDP.
class DuoRoom {
public:
    explicit DuoRoom(std::function<std::unique_ptr<gk::ScoreTransport>()> makeNet);
    ~DuoRoom();
    DuoRoom(const DuoRoom&) = delete;
    DuoRoom& operator=(const DuoRoom&) = delete;

    nlohmann::json host(const nlohmann::json& bind);
    nlohmann::json join(const nlohmann::json& addr);
    nlohmann::json frame(const nlohmann::json& input);
    void stop();

private:
    void startNet();
    void run();
    void handlePacket(const unsigned char* p, int n);
    void queueBytes(const unsigned char* p, int n);
    void sendHello();
    void sendJoin();
    void sendInput(int packed);
    void sendAuth();
    void sendBye();
    void applyAuth(int tick, const uint16_t* in0, const uint16_t* in1, int nHist);
    nlohmann::json picture(const nlohmann::json& input, bool predict);
    void startSim();
    void drainInbox();
    int64_t nowMs() const;

    std::function<std::unique_ptr<gk::ScoreTransport>()> makeNet_;
    std::unique_ptr<gk::ScoreTransport> net_;
    std::string room_;
    std::string topic_;
    std::string netStatus_;
    std::string netText_;
    bool netUp_ = false;
    bool hosting_ = false;
    bool joined_ = false;
    bool helloed_ = false;
    bool peerReady_ = false;
    int seat_ = 0;
    int mapId_ = kMapPark;
    std::string seedHex_;
    gk::Rng rng_;
    Sim auth_;
    Sim pred_;
    int lastAim_ = 0;
    int lastHostIn_ = 0;
    int lastGuestIn_ = 0;
    int liveIn_ = 0;
    int lastSentIn0_ = -1;
    int lastSentIn1_ = -1;
    int64_t lastAuthMs_ = 0;
    int64_t lastJoinMs_ = 0;
    int64_t lastHelloMs_ = 0;
    static constexpr int kHist = 8;
    uint16_t hist0_[kHist] = {};
    uint16_t hist1_[kHist] = {};
    int histN_ = 0;
    int authTick_ = -1;

    std::mutex netMu_;
    std::deque<std::vector<unsigned char>> inbox_;
    std::vector<unsigned char> pendingOut_;
    bool haveOut_ = false;
    std::atomic<bool> stop_{true};
    std::thread worker_;
};

}
