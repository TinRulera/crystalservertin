"""Check Crystal packet routing. Optionally compare the official Linux message registry offline."""
import re
import subprocess
import sys
import tempfile
from hashlib import sha256
from pathlib import Path

protocol = Path("src/server/network/protocol/protocolgame.cpp").read_text()
wheel = Path("src/creatures/players/wheel/player_wheel.cpp").read_text()
# Internal protobuf tag, Crystal wire byte, handler. Keep these namespaces separate.
incoming = {
    "RequestSkillWheel": (0x60, 0x61, "parseOpenWheel"),
    "ApplySkillWheel": (0x61, 0x62, "parseSaveWheel"),
    "GemAtelier": (0xE6, 0xE7, "parseWheelGemAction"),
    "Taskboard": (0x5E, 0x5F, "parseBountyTaskAction"),
    "OpenRewardWall": (0xD7, 0xD8, "parseOpenDailyReward"),
    "DailyRewardHistory": (0xD8, 0xD9, "parseOpenDailyRewardHistory"),
    "CollectDailyReward": (0xD9, 0xDA, "parseSelectDailyReward"),
}
outgoing = {
    "SkillWheel": (0x5E, 0x5F, "sendOpenWheelWindow"),
    "GemAtelierGemResponse": (0xC4, 0xC5, "sendGemAtelierGemRevealed"),
    "Taskboard": (0x5A, 0x5B, "sendBountyTaskData"),
    "OpenRewardWall": (0xE1, 0xE2, "sendOpenRewardWall"),
    "DailyRewardBasic": (0xE3, 0xE4, "sendDailyRewardBasic"),
    "DailyRewardHistory": (0xE4, 0xE5, "sendDailyRewardHistory"),
    "DailyRewardCollectionState": (0xDD, 0xDE, "sendDailyRewardCollectionState"),
}


def function(source, name):
    start = source.index("::" + name + "(")
    return source[source.rindex("void ", 0, start):source.index("\n}", start)+2]


dispatcher = function(protocol, "parsePacketFromDispatcher")
for _, wire, handler in incoming.values():
    assert re.search(rf"case 0x{wire:02X}:.*?\n\s*{handler}\(msg\)", dispatcher), handler
for name, (_, wire, writer) in outgoing.items():
    body = function(wheel if name == "SkillWheel" else protocol, writer)
    assert f".addByte(0x{wire:02X});" in body, writer
print("OK: 7 incoming and 7 outgoing Crystal routes")

if len(sys.argv) > 1:
    # Pinned ELF build. Match protobuf name pointers to default instances and
    # then to the corresponding tag/instance pairs. No executable is launched.
    data = Path(sys.argv[1]).read_bytes()
    assert sha256(data).hexdigest() == "6b213f66f2754b1656e82e1147922942a8f35159b168f96ac4db2e6f6e764938"
    for side, routes in [("client", incoming), ("server", outgoing)]:
        for name, (tag, _, _) in routes.items():
            label = f"tibia.protobuf.protocol.Game{side}Message{name}".encode() + b"\0"
            address = data.index(label)
            descriptor = data.index(address.to_bytes(8, "little"), 0x31E8A40, 0x342B550)
            instance = data[descriptor+8:descriptor+16]
            assert tag.to_bytes(8, "little") + instance in data[0x3200000:0x3210000], name
    print("OK: 14 official 15.40.caad4a internal message tags")

# Compile the actual parser against a recording game backend. Failed reads in
# NetworkMessage can yield zero, so every truncated prefix must be rejected.
parser = function(protocol, "parseBountyTaskAction")
methods = set(re.findall(r"g_game\(\)\.(\w+)\(", parser))
cpp = """
#include <array>
#include <cassert>
#include <cstdint>
#include <vector>
struct NetworkMessage {
    std::vector<uint8_t> data;
    size_t pos = 0;
    bool canRead(int n) { return pos + n <= data.size(); }
    bool isOverrun() { return false; }
    uint8_t getByte() { assert(canRead(1)); return data[pos++]; }
    template<class T> T get() { auto lo = getByte(); return lo | (getByte() << 8); }
};
enum { BOUNTY_TASKS_ENABLED, WEEKLY_TASKS_ENABLED };
struct Backend {
    int calls = 0;
    int getID() { return 1; }
    bool getBoolean(int) { return true; }
    void warn(...) {}
""" + "".join(f"    void {method}(...) {{ ++calls; }}\n" for method in sorted(methods)) + """
} backend;
Backend& g_game() { return backend; }
Backend& g_configManager() { return backend; }
Backend& g_logger() { return backend; }
struct ProtocolGame {
    Backend* player = &backend;
    bool oldProtocol = false;
    void parseBountyTaskAction(NetworkMessage&);
};
""" + parser + """
int main() {
    ProtocolGame p;
    const int sizes[] = {1,1,3,1,1,2,1,2,2,2,1,3,1,3,3,5,5};
    for (uint8_t op=0; op<17; ++op) {
        for (int n=0; n<=sizes[op]; ++n) {
            NetworkMessage msg;
            msg.data.resize(n);
            if (n) msg.data[0] = op;
            backend.calls = 0;
            p.parseBountyTaskAction(msg);
            assert(backend.calls == (n == sizes[op]));
            if (backend.calls) assert(msg.pos == msg.data.size());
        }
    }
    for (NetworkMessage msg : {NetworkMessage{{2,1,2}}, {{11,0,1}}, {{13,0,1}},
                               {{14,0,1}}, {{15,0,1,1,0}}, {{16,0,1,1,0}}, {{255}}}) {
        backend.calls = 0;
        p.parseBountyTaskAction(msg);
        assert(!backend.calls);
    }
}
"""
with tempfile.TemporaryDirectory() as temp:
    exe = Path(temp) / "parser"
    subprocess.run(["g++", "-std=c++20", "-include", "cstddef", "-x", "c++", "-", "-o", str(exe)],
                   input=cpp, text=True, check=True)
    subprocess.run([str(exe)], check=True)
print("OK: 17 Task Board actions, truncated packets, invalid slots and Elite flag")
