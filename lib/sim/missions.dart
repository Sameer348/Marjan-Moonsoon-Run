import 'city.dart';
import 'entities.dart';

/// One objective. [say] is the line shown when the step starts.
sealed class Step {
  const Step(this.goal, {this.say, this.time});
  final String goal;
  final (String, String)? say;
  final double? time;
}

/// Reach a place. [withCar] means the mission vehicle has to come too.
class Go extends Step {
  const Go(super.goal, this.to, {this.withCar = false, super.say, super.time});
  final P to;
  final bool withCar;
}

/// A mission vehicle waits at [at]; get in.
class Take extends Step {
  const Take(super.goal, this.type, this.at, this.yaw, {this.heat = 0, super.say});
  final CarType type;
  final P at;
  final double yaw;
  final int heat; // owner calls the wardens
}

class Fight extends Step {
  const Fight(super.goal, this.at, this.count, {this.armed = 0, this.boss = false, super.say});
  final P at;
  final int count, armed;
  final bool boss;
}

/// Stop a fleeing vehicle by ramming or shooting it.
class Wreck extends Step {
  const Wreck(super.goal, this.type, this.at, {super.say, super.time});
  final CarType type;
  final P at;
}

/// Touch every point; [ordered] makes it a checkpoint race.
class Gather extends Step {
  const Gather(super.goal, this.points, {this.ordered = false, super.say, super.time});
  final List<P> points;
  final bool ordered;
}

class LoseHeat extends Step {
  const LoseHeat(super.goal, this.heat, {super.say});
  final int heat;
}

class Mission {
  const Mission(this.title, this.brief, this.start, this.reward, this.steps, this.outro);
  final String title, brief, outro;
  final P start;
  final int reward;
  final List<Step> steps;
}

const _garage = P(-40, -72);

/// Every coordinate sits on a road or pavement; missions_test drives them all.
const story = <Mission>[
  Mission('Rain Check', 'Home after nine years. The ferry has left and so has the sun.',
      P(-256, -128), 300, [
    Take('Get in Uncle Bashir\'s Phut-Phut', CarType.rickshaw, P(-247.5, -110), 0,
        say: ('Bashir', 'Zari! Left the engine warm for you. Mind the clutch, it bites.')),
    Go('Drive to the family garage', _garage, withCar: true,
        say: ('Bashir', 'The Ledger put a lock on your father\'s garage. Come and see.')),
  ], 'The sign still says Khan & Daughter. The lock says otherwise.'),
  Mission('Chai Run', 'Bashir\'s stall is behind on orders. Hot tea waits for no one.',
      _garage, 450, [
    Gather('Collect the chai flasks', [P(-64, -40), P(0, -128), P(64, -70), P(100, -128)],
        time: 150, say: ('Bashir', 'Four flasks, one storm. Take any ride you like.')),
    Go('Bring them to the harbour stall', P(-168, -56), time: 110),
  ], 'The dock crew drinks, the dock crew talks. Sood runs the Ledger now.'),
  Mission('Loose Change', 'Collectors are leaning on the kite sellers.',
      P(-32, 72), 700, [
    Fight('Knock out the collectors', P(-64, 100), 3,
        say: ('Meher', 'They want rent for the pavement. The pavement, Zari!')),
    Go('Check on Meher\'s kite shop', P(-32, 72)),
  ], 'Meher presses an old pulse launcher into your hand. "For rats," she says.'),
  Mission('Borrowed Nawab', 'A Ledger car has the lock\'s key in its glovebox.',
      _garage, 900, [
    Take('Take the Ledger\'s Nawab', CarType.sedan, P(136.5, 40), 0, heat: 2,
        say: ('Bashir', 'White Nawab, outside Glasswater. Their driver naps at noon.')),
    LoseHeat('Shake off the wardens', 2,
        say: ('Zari', 'He was not napping.')),
    Go('Bring the Nawab to the garage', _garage, withCar: true),
  ], 'The lock opens. Inside: dust, a lift, and Father\'s toolbox.'),
  Mission('Kite Street Dash', 'Win the street\'s respect before you ask for its help.',
      P(0, 128), 1100, [
    Gather('Beat the clock through the bazaar',
        [P(64, 128), P(64, 64), P(128, 64), P(128, -64), P(0, -64), P(-64, -64), P(-64, 64), P(0, 128)],
        ordered: true, time: 130,
        say: ('Meher', 'Rooftops are watching. Do not embarrass me.')),
  ], 'By evening there is a kite with your name on it.'),
  Mission('Torn Pages', 'A courier is moving the Ledger\'s real account book.',
      P(-72, 40), 1300, [
    Wreck('Stop the courier\'s car', CarType.hatch, P(-64, 128),
        say: ('Bashir', 'Green Mithu, heading uptown. Stop it, do not lose it.')),
    Gather('Pick up the scattered pages', [P(-64, 170), P(-20, 192), P(40, 192)]),
  ], 'Half the families in Marjan owe a debt that was already paid.'),
  Mission('Dock Shift', 'Smuggle the honest ledgers out under a load of onions.',
      P(-168, -56), 1500, [
    Take('Climb into the Jhilmil truck', CarType.truck, P(-247.5, 30), 3.14159,
        say: ('Bashir', 'She is loud, she is slow, she is beautiful. Like me.')),
    Go('Deliver the truck to Tea Hills', P(64, 192), withCar: true, time: 170),
  ], 'The old judge starts reading. She does not stop for dinner.'),
  Mission('Blackout', 'Sood\'s cameras need power. The city\'s fuse boxes do not need Sood.',
      P(72, 168), 1700, [
    Gather('Pull five fuses in Glasswater',
        [P(136, 60), P(184, 0), P(200, 68), P(248, 60), P(200, 132)], time: 200,
        say: ('Meher', 'Five boxes. Pull them all and he goes blind.')),
    LoseHeat('The alarm is out. Disappear', 3),
  ], 'For one hour you can see the stars over Glasswater.'),
  Mission('Tea Hills Terms', 'The collectors have the judge\'s house surrounded.',
      P(64, 192), 2000, [
    Fight('Clear the judge\'s street', P(0, 200), 5, armed: 2,
        say: ('Judge Rahat', 'I have been threatened by better men. Do hurry, though.')),
    Go('Knock on the judge\'s door', P(-64, 192)),
  ], 'The judge signs the first order with a very steady hand.'),
  Mission('The Cheel', 'Sood\'s own car. Fast, orange, and about to be evidence.',
      P(32, -72), 2400, [
    Take('Take Sood\'s Cheel', CarType.sport, P(247.5, 100), 3.14159, heat: 2,
        say: ('Meher', 'It is only borrowing if the judge says so. She says so.')),
    Go('Reach the ferry pier before the tide', P(-256, -128), withCar: true, time: 170),
    LoseHeat('Lose the wardens', 2),
  ], 'In the boot: every signature the judge still needed.'),
  Mission('Monsoon Night', 'Sood has bought the night shift. Give them a night.',
      P(88, 72), 2800, [
    LoseHeat('Draw the wardens away and escape', 4,
        say: ('Judge Rahat', 'I need them away from the courthouse. Be a nuisance.')),
    Go('Meet at the clocktower', P(-20, 0)),
  ], 'At midnight the order is stamped. Only Sood is left.'),
  Mission('Paid in Full', 'Sood is running. Collect.',
      _garage, 10000, [
    Fight('Break through Sood\'s guards', P(192, 100), 6, armed: 3, boss: true,
        say: ('Sood', 'Everyone in this city owes me, Miss Khan. Even you.')),
    Wreck('Stop Sood\'s getaway car', CarType.sedan, P(192, 128),
        say: ('Zari', 'Check your own column, Sood.')),
    Go('Go home', _garage),
  ], 'New paint on the old sign: Khan & Daughter. Open all monsoon.'),
];

/// Pickup and drop points for endless courier runs.
const courierStops = [
  P(-256, 0), P(-128, 160), P(0, 224), P(128, 100), P(256, -40), P(160, -192),
  P(0, -256), P(-160, -192), P(-64, 32), P(64, -32), P(224, 192), P(-192, 256),
];
