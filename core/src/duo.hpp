#pragma once
#include "sim.hpp"
#include <nlohmann/json.hpp>
#include <cstdint>
#include <string>

namespace peer_swarm {

// Two-player practice on one park map. Handshake shares map id + seed once;
// after that only packed move/aim/fire inputs. Host steps both. Guest predicts
// locally from the last host input. No Delivery, no RLN, no score post.
class DuoRoom {
public:
    DuoRoom();
    ~DuoRoom();
    DuoRoom(const DuoRoom&) = delete;
    DuoRoom& operator=(const DuoRoom&) = delete;

    nlohmann::json host(const nlohmann::json& bind);
    nlohmann::json join(const nlohmann::json& addr);
    nlohmann::json frame(const nlohmann::json& input);
    void stop();

private:
    void closeSock();
    void pumpRecv();
    void sendToPeer(const unsigned char* p, int n);
    void sendHello();
    void sendJoin();
    void sendInput(int packed);
    void sendAuth();
    void applyAuth(int tick, const uint16_t* in0, const uint16_t* in1, int nHist);
    nlohmann::json picture(const nlohmann::json& input, bool predict);
    void startSim();

    int sock_ = -1;
    bool hosting_ = false;
    bool joined_ = false;
    bool helloed_ = false;
    int seat_ = 0;
    int mapId_ = kMapPark;
    std::string seedHex_;
    uint32_t peerIp_ = 0;
    uint16_t peerPort_ = 0;
    gk::Rng rng_;
    Sim auth_;
    Sim pred_;
    int lastAim_ = 0;
    int lastHostIn_ = 0;
    int lastGuestIn_ = 0;
    int liveIn_ = 0;
    static constexpr int kHist = 8;
    uint16_t hist0_[kHist] = {};
    uint16_t hist1_[kHist] = {};
    int histN_ = 0;
    int authTick_ = -1;
};

}
