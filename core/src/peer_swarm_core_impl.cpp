#include "peer_swarm_core_impl.h"
#include "peer_swarm_host.h"
#include "delivery_scores.h"
#include "rln_claim.h"

struct PeerSwarmCorePrivate { std::unique_ptr<gk::Host> host; };

PeerSwarmCoreImpl::PeerSwarmCoreImpl() : d(new PeerSwarmCorePrivate) {
    d->host = peer_swarm::makeHost([this] { return instancePersistencePath(); },
                                   [] { return gk::deliveryTransport("peer_swarm_core"); },
                                   [] { return std::make_unique<gk::RlnClaim>("peer_swarm_core", gk::ClaimTarget::fromEnv("PEER_SWARM")); });
}
PeerSwarmCoreImpl::~PeerSwarmCoreImpl() { delete d; }

std::string PeerSwarmCoreImpl::snapshot() { return d->host->snapshot(); }
std::string PeerSwarmCoreImpl::newGame(const std::string& optionsJson) { return d->host->newGame(optionsJson); }
std::string PeerSwarmCoreImpl::frame(const std::string& gameId, const std::string& inputJson) { return d->host->frame(gameId, inputJson); }
std::string PeerSwarmCoreImpl::abandon(const std::string& gameId) { return d->host->abandon(gameId); }
std::string PeerSwarmCoreImpl::record(const std::string& gameId) { return d->host->record(gameId); }
std::string PeerSwarmCoreImpl::checkRecord(const std::string& seedHex, const std::string& recordJson) { return d->host->checkRecord(seedHex, recordJson); }
std::string PeerSwarmCoreImpl::produce_auth(const std::string& requestJson) { return d->host->produceAuth(requestJson); }
std::string PeerSwarmCoreImpl::verify_auth(const std::string& requestJson) { return d->host->verifyAuth(requestJson); }
std::string PeerSwarmCoreImpl::postScore(const std::string& gameId) { return d->host->postScore(gameId); }
std::string PeerSwarmCoreImpl::leaderboard() { return d->host->leaderboard(10); }
std::string PeerSwarmCoreImpl::nickname() { return d->host->nickname(); }
std::string PeerSwarmCoreImpl::setNickname(const std::string& name) { return d->host->setNickname(name); }
std::string PeerSwarmCoreImpl::claim(const std::string& gameId) { return d->host->claim(gameId); }
std::string PeerSwarmCoreImpl::claimStatus(const std::string& gameId) { return d->host->claimStatus(gameId); }
