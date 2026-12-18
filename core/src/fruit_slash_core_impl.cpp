#include "fruit_slash_core_impl.h"
#include "fruit_slash_host.h"
#include "delivery_scores.h"
#include "rln_claim.h"

struct FruitSlashCorePrivate { std::unique_ptr<gk::Host> host; };

FruitSlashCoreImpl::FruitSlashCoreImpl() : d(new FruitSlashCorePrivate) {
    d->host = fruit_slash::makeHost([this] { return instancePersistencePath(); },
                                    [] { return gk::deliveryTransport("fruit_slash_core"); },
                                    [] { return std::make_unique<gk::RlnClaim>("fruit_slash_core", gk::ClaimTarget::fromEnv("FRUIT_SLASH")); });
}
FruitSlashCoreImpl::~FruitSlashCoreImpl() { delete d; }

std::string FruitSlashCoreImpl::snapshot() { return d->host->snapshot(); }
std::string FruitSlashCoreImpl::newGame(const std::string& optionsJson) { return d->host->newGame(optionsJson); }
std::string FruitSlashCoreImpl::frame(const std::string& gameId, const std::string& inputJson) { return d->host->frame(gameId, inputJson); }
std::string FruitSlashCoreImpl::abandon(const std::string& gameId) { return d->host->abandon(gameId); }
std::string FruitSlashCoreImpl::record(const std::string& gameId) { return d->host->record(gameId); }
std::string FruitSlashCoreImpl::checkRecord(const std::string& seedHex, const std::string& recordJson) { return d->host->checkRecord(seedHex, recordJson); }
std::string FruitSlashCoreImpl::produce_auth(const std::string& requestJson) { return d->host->produceAuth(requestJson); }
std::string FruitSlashCoreImpl::verify_auth(const std::string& requestJson) { return d->host->verifyAuth(requestJson); }
std::string FruitSlashCoreImpl::postScore(const std::string& gameId) { return d->host->postScore(gameId); }
std::string FruitSlashCoreImpl::leaderboard() { return d->host->leaderboard(10); }
std::string FruitSlashCoreImpl::nickname() { return d->host->nickname(); }
std::string FruitSlashCoreImpl::setNickname(const std::string& name) { return d->host->setNickname(name); }
std::string FruitSlashCoreImpl::claim(const std::string& gameId) { return d->host->claim(gameId); }
std::string FruitSlashCoreImpl::claimStatus(const std::string& gameId) { return d->host->claimStatus(gameId); }
