"""Run from the repo root. Exercise production packet writers and task arithmetic without a DB."""
import re
import subprocess
import tempfile
import xml.etree.ElementTree as ET
from pathlib import Path


def block(path, start, end):
    source = Path(path).read_text()
    i = source.index(start)
    return source[i:source.index(end, i)]


wheel = 'src/creatures/players/wheel/player_wheel.'
tasks = 'src/io/iobountytasks.'
rules = block(tasks+'hpp', 'enum BountyTaskDifficulty_t', 'class IOBountyTasks')
bonuses = block(tasks+'cpp', 'uint16_t IOBountyTasks::getTalismanUpgradeCost',
                'uint16_t IOBountyTasks::getBountyTalismanBonus')
gem = block(wheel+'hpp', 'struct PlayerWheelGem {', 'void save(') + '};'
index = block(wheel+'cpp', 'uint16_t PlayerWheel::getGemIndex', 'void PlayerWheel::destroyGem')
packet = block(wheel+'cpp', 'void PlayerWheel::addGems(', 'void PlayerWheel::addGradeModifiers')
packet = re.sub(r'^.*g_logger.*$', '', packet + index, flags=re.M)
source = """
#include <algorithm>
#include <array>
#include <cassert>
#include <cstdint>
#include <string>
#include <vector>
#include "src/enums/player_wheel.hpp"
using namespace std;
""" + rules + """
class IOBountyTasks {
public:
    static uint16_t getTalismanUpgradeCost(uint16_t);
    static uint32_t getTalismanBonusHundredths(uint16_t, uint8_t);
    static void recalculateTalismanBonuses(BountyTalismanTier &, uint8_t);
};
""" + bonuses + gem + """
struct NetworkMessage {
    vector<uint8_t> bytes;
    void addByte(uint8_t v) { bytes.push_back(v); }
    template<typename T> void add(T v) {
        for (size_t i=0; i<sizeof(T); i++) addByte(v >> (8*i));
    }
};
struct PlayerWheel {
    array<PlayerWheelGem,8> m_activeGems{};
    vector<PlayerWheelGem> m_revealedGems;
    void addGems(NetworkMessage&) const;
    uint16_t getGemIndex(const string&) const;
};
""" + packet + """
int main() {
    BountyTaskData b;
    assert(b.rerollLimit()==10 && b.eliteReward(BOUNTY_GRADE_PLATINUM)==0);
    b.elite=true;
    b.selectedDifficulty=BOUNTY_DIFFICULTY_MASTER;
    assert(b.eliteReward(BOUNTY_GRADE_PLATINUM)==480);
    assert(b.eliteReward(BOUNTY_GRADE_GOLD)==240);
    b.state=BOUNTY_STATE_ACTIVE;
    b.activeTask.raceId=3001;
    b.activeTask.requiredKills=50;
    assert(b.eliteTarget(3001) && !b.eliteTarget(3002));
    b.activeTask.currentKills=50;
    assert(!b.eliteTarget(3001));
    b.doubleReroll=true;
    b.weeklyTalisman=true;
    b.elitePromotion=50;
    assert(b.rerollLimit()==20 && !b.elitePrice(0) && !b.elitePrice(1) && !b.elitePrice(2));
    BountyTalismanTier t;
    for (int n=0; n<=355; ++n) {
        t.level=n;
        IOBountyTasks::recalculateTalismanBonuses(t,0);
        assert(t.bonusHundredths==(n<=15 ? 250+n*50 : n<=55 ? 1000+(n-15)*25 : 2000+(n-55)*10));
        assert((t.bountyPointsToUpgrade>0)==(n<355));
        assert(IOBountyTasks::getTalismanBonusHundredths(n,3)==2*t.bonusHundredths);
    }
    PlayerWheel w;
    for (int i=0; i<=300; ++i) {
        PlayerWheelGem g;
        g.uuid=to_string(i);
        g.quality=static_cast<WheelGemQuality_t>(i%3);
        w.m_revealedGems.push_back(g);
    }
    for (int mask=0; mask<256; ++mask) {
        w.m_activeGems={};
        const int ids[]={0,1,2,300,299,298,296,293};
        for (int i=0; i<8; ++i)
            if (mask & (128>>i)) w.m_activeGems[i]=w.m_revealedGems[ids[i]];
        NetworkMessage msg;
        w.addGems(msg);
        size_t pos=0;
        auto byte=[&](){return msg.bytes.at(pos++);};
        auto word=[&](){int low=byte();return low+256*byte();};
        assert(byte()==mask);
        for (int i=0; i<8; ++i) if (mask & (128>>i)) assert(word()==ids[i]);
        assert(word()==301);
        for (int i=0; i<=300; ++i) {
            assert(word()==i && byte()==0 && byte()==i%3);
            pos+=1+i%3;
        }
        assert(pos==msg.bytes.size());
    }
}
"""
with tempfile.TemporaryDirectory() as temp:
    exe = Path(temp)/'test'
    subprocess.run(['g++', '-std=c++20', '-I.', '-x', 'c++', '-', '-o', str(exe)], input=source, text=True, check=True)
    subprocess.run([str(exe)], check=True)
days = ET.parse('data/XML/dailyrewards.xml').findall('rewards/reward')
assert [int(d.get('day')) for d in days] == list(range(1,8))
assert [int(d.get('freeAccount')) for d in days] == [2,1,1,10,3,1,20]
assert [int(d.get('premiumAccount')) for d in days] == [4,2,1,25,6,2,50]
assert days[2].find('item').get('id') == '25718'
schema = Path('schema.sql').read_text()
for col in re.findall(r'(?:ADD COLUMN|MODIFY) ([^,\n]+)', Path('data/migrations/70.lua').read_text()):
    assert col in schema, col
print('OK: 256 vessel masks, 301 gem IDs, Elite/Platinum, 356 talisman levels, rewards, schema 70')
