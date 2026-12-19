#pragma once

#include <string>
#include <cstdint>
#include "logos_module_context.h"

struct PeerSwarmCorePrivate;

/**
 * PeerSwarmCoreImpl — Peer Swarm on gamekit (the Logos game SDK).
 *
 * The view only draws and sends keys. This module runs the rules, records the game,
 * proves every chunk with proof of work, checks a finished game the way the gifter will,
 * and signs the claim (produce_auth). verify_auth is the gifter's side.
 *
 * Module glue rules: every public method returns a JSON string, no default arguments, at most
 * 4 arguments, no trailing comments on declarations.
 */
class PeerSwarmCoreImpl : public LogosModuleContext
{
public:
    PeerSwarmCoreImpl();
    ~PeerSwarmCoreImpl() override;

    std::string snapshot();

    std::string newGame(const std::string& optionsJson);

    std::string frame(const std::string& gameId, const std::string& inputJson);

    std::string abandon(const std::string& gameId);

    std::string record(const std::string& gameId);

    std::string checkRecord(const std::string& seedHex, const std::string& recordJson);

    std::string produce_auth(const std::string& requestJson);

    std::string verify_auth(const std::string& requestJson);

    std::string postScore(const std::string& gameId);

    std::string leaderboard();

    std::string nickname();

    std::string setNickname(const std::string& name);

    std::string claim(const std::string& gameId);

    std::string claimStatus(const std::string& gameId);

    std::string duoHost(const std::string& bindJson);

    std::string duoJoin(const std::string& addrJson);

    std::string duoFrame(const std::string& inputJson);

    std::string duoStop();

private:
    PeerSwarmCorePrivate* d;
};
