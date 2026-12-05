// The players in the game: India cricketers, past and present, so friends can
// draft their dream XI. Names only: no photos, no team logos. The numbers are
// rough game ratings for fun, not official figures. Change them freely; ids
// must stay unique.
//
// name:  full name, shown on the draft cards
// short: the name used on the scoreboard
// role:  bat | wk (wicketkeeper) | ar (all-rounder) | bowl
// bat, bowl: skill from 0 to 100
// type:  how they bowl: fast | medium | off (finger spin) | leg (wrist spin)
// hand:  'L' for a left-handed batter (right-handed if left out)
// arm:   'L' for a left-arm bowler (right-arm if left out)

const ROSTER = [
  // Batters
  { id: 'p01', name: 'Virat Kohli', short: 'Kohli', role: 'bat', bat: 95, bowl: 15, type: 'medium' },
  { id: 'p02', name: 'Rohit Sharma', short: 'Rohit', role: 'bat', bat: 93, bowl: 14, type: 'off' },
  { id: 'p03', name: 'Sachin Tendulkar', short: 'Sachin', role: 'bat', bat: 97, bowl: 42, type: 'leg' },
  { id: 'p04', name: 'Shubman Gill', short: 'Gill', role: 'bat', bat: 89, bowl: 8, type: 'off' },
  { id: 'p05', name: 'Yashasvi Jaiswal', short: 'Jaiswal', role: 'bat', bat: 88, bowl: 14, type: 'leg', hand: 'L' },
  { id: 'p06', name: 'Suryakumar Yadav', short: 'Surya', role: 'bat', bat: 91, bowl: 12, type: 'off' },
  { id: 'p07', name: 'Shreyas Iyer', short: 'Iyer', role: 'bat', bat: 85, bowl: 16, type: 'leg' },
  { id: 'p08', name: 'Rahul Dravid', short: 'Dravid', role: 'bat', bat: 88, bowl: 6, type: 'off' },
  { id: 'p09', name: 'Sourav Ganguly', short: 'Ganguly', role: 'bat', bat: 88, bowl: 44, type: 'medium', hand: 'L' },
  { id: 'p10', name: 'Virender Sehwag', short: 'Sehwag', role: 'bat', bat: 90, bowl: 36, type: 'off' },
  { id: 'p11', name: 'Gautam Gambhir', short: 'Gambhir', role: 'bat', bat: 85, bowl: 6, type: 'leg', hand: 'L' },
  { id: 'p12', name: 'Shikhar Dhawan', short: 'Dhawan', role: 'bat', bat: 86, bowl: 10, type: 'off', hand: 'L' },
  { id: 'p13', name: 'Suresh Raina', short: 'Raina', role: 'bat', bat: 87, bowl: 46, type: 'off', hand: 'L' },
  { id: 'p14', name: 'Tilak Varma', short: 'Tilak', role: 'bat', bat: 83, bowl: 30, type: 'off', hand: 'L' },
  { id: 'p15', name: 'Rinku Singh', short: 'Rinku', role: 'bat', bat: 83, bowl: 10, type: 'off', hand: 'L' },
  { id: 'p16', name: 'Abhishek Sharma', short: 'Abhishek', role: 'bat', bat: 86, bowl: 44, type: 'off', hand: 'L', arm: 'L' },
  // Wicketkeepers
  { id: 'p17', name: 'MS Dhoni', short: 'Dhoni', role: 'wk', bat: 90, bowl: 8, type: 'medium' },
  { id: 'p18', name: 'Rishabh Pant', short: 'Pant', role: 'wk', bat: 88, bowl: 5, type: 'medium', hand: 'L' },
  { id: 'p19', name: 'KL Rahul', short: 'KL Rahul', role: 'wk', bat: 87, bowl: 5, type: 'medium' },
  { id: 'p20', name: 'Sanju Samson', short: 'Samson', role: 'wk', bat: 84, bowl: 5, type: 'off' },
  { id: 'p21', name: 'Ishan Kishan', short: 'Kishan', role: 'wk', bat: 81, bowl: 5, type: 'off', hand: 'L' },
  // All-rounders
  { id: 'p22', name: 'Hardik Pandya', short: 'Hardik', role: 'ar', bat: 84, bowl: 80, type: 'fast' },
  { id: 'p23', name: 'Ravindra Jadeja', short: 'Jadeja', role: 'ar', bat: 80, bowl: 87, type: 'off', hand: 'L', arm: 'L' },
  { id: 'p24', name: 'Axar Patel', short: 'Axar', role: 'ar', bat: 76, bowl: 84, type: 'off', hand: 'L', arm: 'L' },
  { id: 'p25', name: 'Kapil Dev', short: 'Kapil Dev', role: 'ar', bat: 82, bowl: 88, type: 'fast' },
  { id: 'p26', name: 'Yuvraj Singh', short: 'Yuvraj', role: 'ar', bat: 89, bowl: 72, type: 'off', hand: 'L', arm: 'L' },
  { id: 'p27', name: 'Ravichandran Ashwin', short: 'Ashwin', role: 'ar', bat: 66, bowl: 90, type: 'off' },
  { id: 'p28', name: 'Washington Sundar', short: 'Sundar', role: 'ar', bat: 72, bowl: 79, type: 'off', hand: 'L' },
  { id: 'p29', name: 'Shivam Dube', short: 'Dube', role: 'ar', bat: 82, bowl: 60, type: 'medium', hand: 'L' },
  { id: 'p30', name: 'Irfan Pathan', short: 'Irfan', role: 'ar', bat: 72, bowl: 84, type: 'medium', hand: 'L', arm: 'L' },
  { id: 'p31', name: 'Nitish Kumar Reddy', short: 'Nitish', role: 'ar', bat: 76, bowl: 66, type: 'medium' },
  // Pace bowlers
  { id: 'p32', name: 'Jasprit Bumrah', short: 'Bumrah', role: 'bowl', bat: 22, bowl: 96, type: 'fast' },
  { id: 'p33', name: 'Mohammed Shami', short: 'Shami', role: 'bowl', bat: 28, bowl: 91, type: 'fast' },
  { id: 'p34', name: 'Zaheer Khan', short: 'Zaheer', role: 'bowl', bat: 30, bowl: 90, type: 'fast', arm: 'L' },
  { id: 'p35', name: 'Mohammed Siraj', short: 'Siraj', role: 'bowl', bat: 18, bowl: 87, type: 'fast' },
  { id: 'p36', name: 'Javagal Srinath', short: 'Srinath', role: 'bowl', bat: 32, bowl: 87, type: 'fast' },
  { id: 'p37', name: 'Arshdeep Singh', short: 'Arshdeep', role: 'bowl', bat: 20, bowl: 87, type: 'medium', hand: 'L', arm: 'L' },
  { id: 'p38', name: 'Bhuvneshwar Kumar', short: 'Bhuvneshwar', role: 'bowl', bat: 40, bowl: 86, type: 'medium' },
  { id: 'p39', name: 'Ashish Nehra', short: 'Nehra', role: 'bowl', bat: 12, bowl: 84, type: 'fast', arm: 'L' },
  { id: 'p40', name: 'Ishant Sharma', short: 'Ishant', role: 'bowl', bat: 15, bowl: 82, type: 'fast' },
  { id: 'p41', name: 'Prasidh Krishna', short: 'Prasidh', role: 'bowl', bat: 10, bowl: 81, type: 'fast' },
  { id: 'p42', name: 'Harshit Rana', short: 'Harshit', role: 'bowl', bat: 34, bowl: 79, type: 'fast' },
  // Spin bowlers
  { id: 'p43', name: 'Anil Kumble', short: 'Kumble', role: 'bowl', bat: 35, bowl: 93, type: 'leg' },
  { id: 'p44', name: 'Harbhajan Singh', short: 'Harbhajan', role: 'bowl', bat: 42, bowl: 89, type: 'off' },
  { id: 'p45', name: 'Kuldeep Yadav', short: 'Kuldeep', role: 'bowl', bat: 24, bowl: 89, type: 'leg', hand: 'L', arm: 'L' },
  { id: 'p46', name: 'Varun Chakravarthy', short: 'Varun', role: 'bowl', bat: 10, bowl: 88, type: 'leg' },
  { id: 'p47', name: 'Yuzvendra Chahal', short: 'Chahal', role: 'bowl', bat: 10, bowl: 87, type: 'leg' },
  { id: 'p48', name: 'Ravi Bishnoi', short: 'Bishnoi', role: 'bowl', bat: 18, bowl: 84, type: 'leg' },
  { id: 'p49', name: 'Amit Mishra', short: 'Mishra', role: 'bowl', bat: 26, bowl: 82, type: 'leg' },
];

const BY_ID = Object.fromEntries(ROSTER.map((p) => [p.id, p]));

module.exports = { ROSTER, BY_ID };
