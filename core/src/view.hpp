#pragma once
#include "sim.hpp"
#include <nlohmann/json.hpp>

namespace peer_swarm {

int packFromView(const nlohmann::json& in, int& lastAim);
int64_t jsonNum(const nlohmann::json& j, const char* k, int64_t fallback);
void fillPicture(const Sim& s, const Node& cam, int64_t ww, int64_t hh, nlohmann::json& out);

}
