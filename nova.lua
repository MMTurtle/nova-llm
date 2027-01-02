-- Nova: a small offline assistant for the TI-Nspire CX II (CAS). Lua script app, no Ndless needed.
-- Matches questions to a knowledge base (TF-IDF, synonyms, typo correction, follow-ups),
-- does exact math through the calculator's CAS engine (math.evalStr), converts units,
-- looks up capitals and elements, writes template poems and stories, tells jokes and runs quizzes.
-- Keys: type, [enter] send (or skip typing), [del] erase, up/down scroll, [esc] clear.
platform.apiLevel = "2.0"
local NOVA_VERSION = "1.4.3"
-- knowledge base (format: "you: question | variant" then "bot: answer ## extra detail for 'more'")
local kbText = [==[
you: what is a derivative | derivatives | differentiation | what does a derivative mean
bot: A derivative measures how fast a function is changing: it is the slope of the graph at a point. For example, the derivative of x^2 is 2x. ## Formally, f'(x) is the limit of (f(x+h) - f(x))/h as h goes to 0. I can compute them for you, try typing: derivative of x^3*sin(x)
you: what is an integral | integrals | integration | antiderivative
bot: An integral adds up infinitely many tiny pieces, like the area under a curve. The integral of 2x is x^2 + C. ## A definite integral from a to b gives a number (the net area). An indefinite integral gives a family of antiderivatives, which is why you add + C. Try: integral of x^2 from 0 to 3
you: what is a limit | limits | lim
bot: A limit is the value a function approaches as the input gets closer and closer to some number, even if the function is not defined there. ## Example: sin(x)/x is undefined at x = 0, but its limit as x approaches 0 is 1. Try: limit of sin(x)/x as x approaches 0
you: what is the chain rule | chain rule
bot: The chain rule says the derivative of f(g(x)) is f'(g(x)) * g'(x): differentiate the outside, keep the inside, then multiply by the derivative of the inside. ## Example: d/dx of sin(x^2) = cos(x^2) * 2x.
you: what is the product rule | product rule
bot: The product rule: the derivative of f*g is f'*g + f*g'. ## Example: d/dx of x^2*sin(x) = 2x*sin(x) + x^2*cos(x).
you: what is the quotient rule | quotient rule
bot: The quotient rule: the derivative of f/g is (f'*g - f*g') / g^2. A memory trick is "low d-high minus high d-low, over low squared".
you: what is the power rule | power rule
bot: The power rule: the derivative of x^n is n*x^(n-1). So x^5 becomes 5x^4. ## For integrals it runs backwards: the integral of x^n is x^(n+1)/(n+1) + C, as long as n is not -1.
you: fundamental theorem of calculus | ftc
bot: The fundamental theorem of calculus links derivatives and integrals: if F is an antiderivative of f, then the integral of f from a to b equals F(b) - F(a). Differentiation and integration undo each other.
you: what is the quadratic formula | quadratic formula | quadratic equation
bot: For ax^2 + bx + c = 0, the solutions are x = (-b +/- sqrt(b^2 - 4ac)) / (2a). ## The part under the square root, b^2 - 4ac, is the discriminant. I can solve quadratics for you, try: solve x^2-5x+6=0
you: what is the discriminant | discriminant
bot: The discriminant is b^2 - 4ac from the quadratic formula. If it is positive there are two real solutions, if it is zero there is one, and if it is negative there are two complex solutions.
you: what is the pythagorean theorem | pythagoras | right triangle sides
bot: In a right triangle, a^2 + b^2 = c^2, where c is the hypotenuse (the longest side, across from the right angle). ## Example: legs 3 and 4 give a hypotenuse of 5, since 9 + 16 = 25.
you: what is sohcahtoa | trig ratios | sine cosine tangent | trigonometry
bot: SOH CAH TOA: sin = opposite/hypotenuse, cos = adjacent/hypotenuse, tan = opposite/adjacent. These relate the angles of a right triangle to its sides. ## You can also use reciprocal functions: csc = 1/sin, sec = 1/cos, cot = 1/tan.
you: what is the unit circle | unit circle
bot: The unit circle is a circle of radius 1 centered at the origin. A point at angle t on it has coordinates (cos t, sin t), which is how sine and cosine are defined for any angle. ## Key values: at 30 degrees (pi/6) the point is (sqrt(3)/2, 1/2), at 45 degrees (pi/4) it is (sqrt(2)/2, sqrt(2)/2), and at 60 degrees (pi/3) it is (1/2, sqrt(3)/2).
you: trig identities | pythagorean identity | identities
bot: The most important trig identity is sin^2(x) + cos^2(x) = 1. Also tan(x) = sin(x)/cos(x). ## Double angle formulas: sin(2x) = 2 sin(x) cos(x) and cos(2x) = cos^2(x) - sin^2(x).
you: law of sines | law of cosines | non right triangle
bot: For any triangle: the law of sines says a/sin(A) = b/sin(B) = c/sin(C), and the law of cosines says c^2 = a^2 + b^2 - 2ab*cos(C). Use them when the triangle has no right angle.
you: radians vs degrees | what is a radian | convert degrees to radians
bot: 180 degrees equals pi radians. To go from degrees to radians multiply by pi/180, and from radians to degrees multiply by 180/pi. One radian is about 57.3 degrees.
you: what is a logarithm | logarithms | log | ln | natural log
bot: A logarithm answers "what power do I need?" log base b of x is the exponent that turns b into x. For example log base 10 of 1000 is 3. ln is the natural log, with base e. ## Log rules: log(ab) = log(a) + log(b), log(a/b) = log(a) - log(b), and log(a^n) = n*log(a).
you: log rules | logarithm rules | properties of logs
bot: Log rules: log(ab) = log a + log b, log(a/b) = log a - log b, log(a^n) = n log a, and the change of base formula is log_b(x) = ln(x)/ln(b).
you: exponent rules | laws of exponents | powers
bot: Exponent rules: a^m * a^n = a^(m+n), a^m / a^n = a^(m-n), (a^m)^n = a^(mn), a^0 = 1, and a^(-n) = 1/a^n.
you: what is slope | slope | gradient | rise over run
bot: Slope is rise over run: m = (y2 - y1) / (x2 - x1). It tells you how steep a line is. Positive slope goes up to the right, negative goes down, and zero is flat.
you: equation of a line | slope intercept form | point slope form | linear equation
bot: Slope-intercept form is y = mx + b, where m is the slope and b is the y-intercept. Point-slope form is y - y1 = m(x - x1), handy when you know one point and the slope.
you: distance formula | midpoint formula | distance between two points
bot: The distance between (x1, y1) and (x2, y2) is sqrt((x2-x1)^2 + (y2-y1)^2). The midpoint is ((x1+x2)/2, (y1+y2)/2).
you: area formulas | area of a circle | area of a triangle | area of a rectangle | area of a trapezoid
bot: Areas: circle = pi*r^2, triangle = (1/2)*base*height, rectangle = length*width, parallelogram = base*height, trapezoid = (1/2)*(b1 + b2)*height.
you: volume formulas | volume of a sphere | volume of a cylinder | volume of a cone | volume of a cube
bot: Volumes: cube = s^3, rectangular box = l*w*h, cylinder = pi*r^2*h, cone = (1/3)*pi*r^2*h, sphere = (4/3)*pi*r^3.
you: circumference | perimeter | circle formula
bot: The circumference of a circle is 2*pi*r, or pi*d. The perimeter of any polygon is the sum of its side lengths.
you: surface area | surface area of a sphere | surface area of a cylinder
bot: Surface areas: cube = 6s^2, sphere = 4*pi*r^2, cylinder = 2*pi*r^2 + 2*pi*r*h.
you: mean median mode | average | what is the median | what is the mode | range
bot: Mean is the average (add everything, divide by how many). Median is the middle value when sorted. Mode is the most common value. Range is max minus min.
you: standard deviation | variance | spread
bot: Standard deviation measures how spread out data is around the mean. Variance is the average squared distance from the mean, and standard deviation is its square root. ## On this calculator, put data in a Lists and Spreadsheet page, then use Menu > Statistics > Stat Calculations > One-Variable Statistics.
you: what is probability | probability | chance | odds
bot: Probability measures how likely something is, from 0 (impossible) to 1 (certain). For equally likely outcomes it is favorable outcomes divided by total outcomes. A fair coin landing heads has probability 1/2. ## For independent events, P(A and B) = P(A)*P(B). For mutually exclusive events, P(A or B) = P(A) + P(B).
you: permutations | combinations | ncr | npr | how many ways
bot: Permutations count ordered arrangements: nPr = n!/(n-r)!. Combinations count unordered groups: nCr = n!/(r!(n-r)!). On this calculator use nPr(n,r) and nCr(n,r). ## Example: choosing 3 people from 10 for a team is nCr(10,3) = 120, but ranking 3 winners out of 10 is nPr(10,3) = 720.
you: what is a factorial | factorial
bot: n factorial (n!) is the product of all whole numbers from 1 to n. 5! = 5*4*3*2*1 = 120, and 0! is defined as 1.
you: what is a prime number | prime numbers | primes
bot: A prime number has exactly two factors: 1 and itself. The first primes are 2, 3, 5, 7, 11, 13, 17, 19, 23 and 29. 2 is the only even prime. ## There are infinitely many primes, which Euclid proved over 2,000 years ago. Ask me something like: is 97 prime
you: gcd | gcf | lcm | greatest common factor | least common multiple
bot: The GCF (or GCD) is the biggest number that divides two numbers evenly. The LCM is the smallest number both divide into. For 12 and 18 the GCF is 6 and the LCM is 36. Ask me: gcd of 84 and 36
you: how to add fractions | fractions | adding fractions | dividing fractions
bot: To add fractions, get a common denominator, then add the numerators: 1/3 + 1/4 = 4/12 + 3/12 = 7/12. To multiply, multiply straight across. To divide, flip the second fraction and multiply.
you: how do percentages work | percent | percentage
bot: Percent means "per hundred". To find p% of a number, multiply by p/100: 15% of 80 = 0.15*80 = 12. To find percent change, use (new - old)/old * 100. Just ask me: 15% of 80
you: what is a ratio | ratios | proportions | what is a proportion | ratios and proportions
bot: A ratio compares two amounts, like 3 cats to 5 dogs, written 3:5 or 3/5. A proportion says two ratios are equal, like 2/4 = 3/6. ## To solve a proportion such as 2/5 = x/20, cross multiply: 5x = 40, so x = 8.
you: order of operations | pemdas | bodmas
bot: Order of operations (PEMDAS): Parentheses, Exponents, Multiplication and Division (left to right), then Addition and Subtraction (left to right).
you: arithmetic sequence | arithmetic series
bot: An arithmetic sequence adds the same amount each time: a_n = a_1 + (n-1)d. The sum of the first n terms is n*(a_1 + a_n)/2.
you: geometric sequence | geometric series
bot: A geometric sequence multiplies by the same ratio r each time: a_n = a_1 * r^(n-1). The sum of the first n terms is a_1*(1 - r^n)/(1 - r). If |r| < 1 the infinite sum is a_1/(1 - r).
you: what is a matrix | matrices | determinant
bot: A matrix is a rectangular grid of numbers. You can add matrices of the same size, multiply them when the inner sizes match, and invert square ones whose determinant is not 0. The determinant of [[a,b],[c,d]] is ad - bc.
you: what is a vector | vectors | dot product | cross product
bot: A vector has both size (magnitude) and direction, like velocity or force. The dot product a.b = |a||b|cos(angle) and is 0 for perpendicular vectors. The cross product of two 3D vectors gives a vector perpendicular to both.
you: complex numbers | imaginary numbers | what is i
bot: Complex numbers have the form a + bi, where i is the imaginary unit with i^2 = -1. They let you take square roots of negative numbers, so sqrt(-9) = 3i.
you: what is a function | functions | f of x
bot: A function takes each input and gives exactly one output, like f(x) = 2x + 1. The vertical line test checks a graph: if a vertical line hits it twice, it is not a function.
you: domain and range | domain | range of a function
bot: The domain is the set of inputs a function allows, and the range is the set of outputs it produces. For f(x) = sqrt(x), the domain is x >= 0 and the range is y >= 0.
you: inverse function | inverse
bot: An inverse function undoes the original: if f(a) = b then f^-1(b) = a. To find it, swap x and y and solve for y. Its graph is the reflection of the original across the line y = x.
you: polynomial | polynomials | degree of a polynomial
bot: A polynomial is a sum of terms like a*x^n with whole-number powers, such as 3x^3 - x + 7. Its degree is the highest power. A degree n polynomial has at most n real roots.
you: exponential growth | exponential decay | compound interest
bot: Exponential growth or decay follows y = a*b^x, or y = a*e^(kx). Compound interest uses A = P(1 + r/n)^(nt), where P is the starting amount, r the yearly rate, n compounds per year and t years.
you: what is pi | pi
bot: Pi is the ratio of any circle's circumference to its diameter, about 3.14159265. It is irrational, so its digits never end or repeat.
you: what is e | eulers number | euler
bot: e is about 2.718281828. It is the base of the natural logarithm and the only base where the function e^x is its own derivative. It shows up in growth, interest and probability.
you: golden ratio | fibonacci | fibonacci sequence
bot: The Fibonacci sequence starts 0, 1, 1, 2, 3, 5, 8, 13, 21... where each term is the sum of the two before it. Ratios of neighbors approach the golden ratio, about 1.618.
you: infinity | what is infinity
bot: Infinity is not a regular number, it describes something without bound. In calculus we say a limit "goes to infinity" when it grows past every number. Some infinities are even bigger than others: there are more real numbers than whole numbers.
you: what are newtons laws | newton's laws | laws of motion | inertia
bot: Newton's three laws: 1) an object keeps its motion unless a net force acts on it (inertia), 2) F = m*a, and 3) every action has an equal and opposite reaction. ## Example of the third law: a rocket pushes gas backward, and the gas pushes the rocket forward.
you: what is gravity | gravity | gravitational acceleration
bot: Gravity is the attraction between masses. Near Earth's surface it accelerates falling objects at about 9.8 m/s^2. ## Newton's law of gravitation: F = G*m1*m2/r^2, with G = 6.674 x 10^-11 N*m^2/kg^2. Einstein's general relativity describes gravity as the curving of spacetime.
you: speed of light | how fast is light | c
bot: Light travels at exactly 299,792,458 meters per second in a vacuum, about 300,000 km/s. Nothing with mass can reach that speed. Sunlight takes about 8 minutes and 20 seconds to reach Earth.
you: what is energy | kinetic energy | potential energy
bot: Energy is the ability to do work, measured in joules. Kinetic energy (motion) is (1/2)mv^2. Gravitational potential energy is mgh. ## Energy is conserved: it changes form, for example from potential to kinetic as a ball falls, but the total stays the same in a closed system.
you: momentum | impulse | conservation of momentum
bot: Momentum is p = m*v. In a collision with no outside forces, total momentum is conserved. Impulse is force times time, and it equals the change in momentum.
you: work and power | what is work | what is power | watts
bot: In physics, work is W = F*d (force times distance in the direction of the force), measured in joules. Power is how fast work is done: P = W/t, measured in watts.
you: speed velocity acceleration | velocity | acceleration | speed
bot: Speed is how fast something moves. Velocity is speed with a direction. Acceleration is how fast velocity changes: a = (change in v)/(time). ## Kinematics for constant acceleration: v = v0 + at, x = x0 + v0*t + (1/2)at^2, and v^2 = v0^2 + 2a(x - x0).
you: ohms law | electricity | voltage | current | resistance | circuits
bot: Ohm's law: V = I*R (voltage = current * resistance). Current is the flow of charge in amps, voltage is the push in volts, and resistance in ohms opposes the flow. Electrical power is P = V*I.
you: what is a wave | waves | frequency | wavelength
bot: A wave carries energy without carrying matter along. Wave speed = frequency * wavelength. Frequency is in hertz (waves per second). ## Sound waves need a medium like air, while light waves can travel through empty space.
you: speed of sound | sound
bot: Sound travels about 343 m/s in air at 20 degrees C, much faster in water (about 1,480 m/s) and faster still in steel. It cannot travel through a vacuum.
you: electromagnetic spectrum | light | colors of light | visible light
bot: The electromagnetic spectrum from long to short wavelength: radio, microwave, infrared, visible light, ultraviolet, X-rays, gamma rays. Visible light runs from red (about 700 nm) to violet (about 400 nm): ROYGBIV.
you: what is an atom | atoms | protons | neutrons | electrons
bot: An atom has a nucleus of protons (positive) and neutrons (neutral), surrounded by electrons (negative). The number of protons is the atomic number and decides which element it is.
you: periodic table | elements | how many elements
bot: The periodic table arranges the 118 known elements by atomic number. Columns (groups) share similar chemistry, like the reactive alkali metals on the left and the unreactive noble gases on the right. ## Ask me things like: symbol for gold, or element 26
you: chemical bonds | ionic bond | covalent bond
bot: Ionic bonds form when electrons transfer from one atom to another (like Na and Cl in salt). Covalent bonds form when atoms share electrons (like H2O). Metallic bonds share a sea of electrons.
you: what is a mole | mole | avogadro
bot: A mole is 6.022 x 10^23 particles (Avogadro's number). The mass of one mole of a substance in grams equals its atomic or molecular mass, so 1 mole of water is about 18 grams.
you: what is ph | ph | acids and bases | acid | base
bot: pH measures how acidic a solution is, on a scale of roughly 0 to 14. 7 is neutral (pure water), below 7 is acidic (lemon juice is about 2), above 7 is basic (bleach is about 13). Each step is a factor of 10.
you: balancing equations | chemical reaction | balance a chemical equation
bot: A chemical equation is balanced when each element has the same number of atoms on both sides, because matter is conserved. Example: 2H2 + O2 -> 2H2O. Change coefficients, never subscripts.
you: states of matter | solid liquid gas | plasma
bot: The main states of matter are solid (fixed shape), liquid (fixed volume, takes the shape of its container), gas (fills its container) and plasma (ionized gas, like in stars and lightning).
you: water | boiling point | freezing point | h2o
bot: Water is H2O: two hydrogen atoms and one oxygen atom. At sea level it freezes at 0 degrees C (32 F) and boils at 100 degrees C (212 F). Ice floats because water expands when it freezes.
you: photosynthesis | how do plants make food
bot: Photosynthesis is how plants use sunlight to turn carbon dioxide and water into glucose and oxygen: 6CO2 + 6H2O + light -> C6H12O6 + 6O2. It happens in chloroplasts using chlorophyll.
you: cellular respiration | respiration | atp
bot: Cellular respiration breaks down glucose with oxygen to release energy as ATP: C6H12O6 + 6O2 -> 6CO2 + 6H2O + energy. It mostly happens in the mitochondria.
you: parts of a cell | cell organelles | mitochondria | nucleus | ribosome | cell
bot: Key cell parts: the nucleus holds DNA, mitochondria make ATP energy, ribosomes build proteins, and the cell membrane controls what goes in and out. Plant cells also have a cell wall and chloroplasts.
you: what is dna | dna | genes | double helix
bot: DNA is the molecule that stores genetic instructions. It is a double helix made of four bases: A pairs with T, and C pairs with G. A gene is a stretch of DNA that codes for a protein. ## Its structure was described in 1953 by Watson and Crick, using X-ray data from Rosalind Franklin.
you: heredity | dominant | recessive | punnett square | genetics
bot: You inherit one copy of each gene from each parent. A dominant allele shows up even with one copy; a recessive one only shows with two copies. A Punnett square predicts offspring: Aa x Aa gives 1 AA : 2 Aa : 1 aa.
you: mitosis | meiosis | cell division
bot: Mitosis makes two identical cells for growth and repair. Meiosis makes four sex cells with half the chromosomes, for reproduction. Human body cells have 46 chromosomes; sperm and egg cells have 23.
you: evolution | natural selection | darwin
bot: Evolution is the change in living things over generations. Through natural selection, traits that help survival and reproduction become more common. Charles Darwin described it in On the Origin of Species (1859).
you: food chain | ecosystem | producers | consumers | food web
bot: In an ecosystem, producers (plants) make food from sunlight, consumers eat other living things, and decomposers break down dead matter. Only about 10% of the energy passes to each level up the food chain.
you: water cycle | evaporation | condensation | precipitation
bot: The water cycle: water evaporates from oceans and lakes, condenses into clouds, falls as precipitation, then collects in rivers, lakes, oceans and groundwater before evaporating again.
you: plate tectonics | earthquakes | volcanoes | tectonic plates
bot: Earth's crust is broken into tectonic plates that slowly move a few centimeters a year. Where they collide, pull apart or slide past each other, you get earthquakes, volcanoes and mountains.
you: types of rocks | rocks | igneous | sedimentary | metamorphic
bot: Igneous rocks form from cooled magma or lava (granite, basalt). Sedimentary rocks form from layers of sediment (sandstone, limestone). Metamorphic rocks are changed by heat and pressure (marble, slate).
you: solar system | planets | how many planets | pluto
bot: Our solar system has 8 planets: Mercury, Venus, Earth, Mars, Jupiter, Saturn, Uranus and Neptune. Jupiter is the biggest. Pluto was reclassified as a dwarf planet in 2006. ## Mnemonic: My Very Educated Mother Just Served Us Nachos.
you: the sun | sun | what is the sun | stars
bot: The Sun is a star, a giant ball of hot plasma powered by nuclear fusion that turns hydrogen into helium. It is about 4.6 billion years old and holds over 99.8% of the solar system's mass.
you: the moon | moon | moon phases | how far is the moon
bot: The Moon is on average about 384,400 km from Earth. It takes about 27 days to orbit us, and we see phases because we view different amounts of its sunlit side. The same side always faces Earth.
you: black hole | black holes
bot: A black hole is a region where gravity is so strong that nothing, not even light, can escape once it crosses the event horizon. Many form when huge stars collapse, and supermassive ones sit at the centers of galaxies.
you: big bang | how old is the universe | universe
bot: The universe began expanding from an extremely hot, dense state about 13.8 billion years ago, an event called the Big Bang. Earth formed about 4.5 billion years ago.
you: climate change | global warming | greenhouse effect
bot: Climate change is the long-term warming of Earth, mainly caused by greenhouse gases like carbon dioxide from burning fossil fuels. These gases trap heat. Earth has warmed by more than 1 degree C since the 1800s.
you: human body | bones | heart | how many bones
bot: An adult human has 206 bones. The heart beats about 60 to 100 times a minute at rest, the brain has about 86 billion neurons, and the skin is the largest organ.
you: world war 1 | ww1 | first world war | world war one
bot: World War I lasted from 1914 to 1918. It was sparked by the assassination of Archduke Franz Ferdinand in Sarajevo, and pitted the Allies (France, Britain, Russia, later the U.S.) against the Central Powers (Germany, Austria-Hungary, the Ottoman Empire). ## Fighting ended with the armistice on November 11, 1918, and the Treaty of Versailles was signed in 1919.
you: world war 2 | ww2 | second world war | world war two
bot: World War II lasted from 1939 to 1945. It began when Germany invaded Poland. The Allies (including Britain, the Soviet Union, the U.S. and China) fought the Axis (Germany, Italy, Japan). ## Key events: Pearl Harbor (December 7, 1941), D-Day (June 6, 1944), Germany's surrender in May 1945, and Japan's surrender in August 1945 after the atomic bombings of Hiroshima and Nagasaki. About 6 million Jews were murdered in the Holocaust.
you: american revolution | revolutionary war | declaration of independence | 1776
bot: The American Revolution (1775 to 1783) was the war in which 13 British colonies won independence. The Declaration of Independence was adopted on July 4, 1776, and the Treaty of Paris ended the war in 1783.
you: us constitution | constitution | bill of rights | amendments
bot: The U.S. Constitution was written in 1787 and took effect in 1789. The Bill of Rights, the first 10 amendments, was ratified in 1791 and protects rights like free speech, religion and a fair trial.
you: civil war | american civil war | lincoln | slavery
bot: The American Civil War (1861 to 1865) was fought between the Union and the Confederacy, mainly over slavery. Abraham Lincoln issued the Emancipation Proclamation in 1863, and the 13th Amendment abolished slavery in 1865.
you: branches of government | three branches | checks and balances | congress
bot: The U.S. government has three branches: legislative (Congress makes laws), executive (the President enforces laws) and judicial (the courts interpret laws). Checks and balances let each branch limit the others.
you: cold war | soviet union | ussr | berlin wall
bot: The Cold War (about 1947 to 1991) was a long rivalry between the United States and the Soviet Union, fought through an arms race, a space race and proxy wars. The Berlin Wall fell in 1989 and the Soviet Union dissolved in 1991.
you: moon landing | apollo 11 | neil armstrong | first man on the moon
bot: Apollo 11 landed on the Moon on July 20, 1969. Neil Armstrong was the first person to walk on it, followed by Buzz Aldrin, while Michael Collins orbited above.
you: roman empire | ancient rome | rome | romans
bot: Rome grew from a city into a republic and then an empire. Augustus became the first emperor in 27 BC. The Western Roman Empire fell in 476 AD, while the Eastern (Byzantine) Empire lasted until 1453.
you: ancient egypt | pyramids | pharaohs | egypt
bot: Ancient Egypt flourished along the Nile for about 3,000 years. The Great Pyramid of Giza was built around 2560 BC for the pharaoh Khufu. Egyptians wrote in hieroglyphics.
you: renaissance | da vinci | michelangelo
bot: The Renaissance (roughly the 1300s to 1600s) was a rebirth of art, science and learning that began in Italy. Famous figures include Leonardo da Vinci, Michelangelo and Galileo.
you: industrial revolution | factories | steam engine
bot: The Industrial Revolution began in Britain around 1760, shifting work from hand tools to machines and factories. Steam engines, textile mills and railways transformed how people lived and worked.
you: french revolution | bastille
bot: The French Revolution began in 1789, with the storming of the Bastille on July 14. It overthrew the monarchy and spread ideas of liberty, equality and fraternity, but also led to the violent Reign of Terror.
you: civil rights movement | martin luther king | mlk | rosa parks
bot: The U.S. civil rights movement of the 1950s and 1960s fought racial segregation and discrimination. Key moments: Brown v. Board of Education (1954), Rosa Parks and the Montgomery bus boycott (1955), the March on Washington with Martin Luther King Jr.'s "I Have a Dream" speech (1963), and the Civil Rights Act (1964).
you: what is democracy | democracy | government types
bot: A democracy is a government where power comes from the people, usually through voting. In a direct democracy people vote on laws themselves; in a representative democracy they elect officials to decide for them.
you: continents | how many continents
bot: There are 7 continents: Asia, Africa, North America, South America, Antarctica, Europe and Australia (Oceania). Asia is the largest by both area and population.
you: oceans | how many oceans | largest ocean
bot: There are 5 oceans: Pacific, Atlantic, Indian, Southern and Arctic. The Pacific is the largest and deepest, covering about a third of Earth's surface.
you: largest country | biggest country | most populous country | population
bot: Russia is the largest country by area. India became the most populous country in 2023, passing China. The world population is over 8 billion.
you: longest river | nile | amazon river
bot: The Nile is usually listed as the longest river, about 6,650 km, though some measurements put the Amazon slightly longer. The Amazon carries by far the most water.
you: tallest mountain | mount everest | everest
bot: Mount Everest is the tallest mountain above sea level, at 8,849 meters (about 29,032 feet), on the border of Nepal and China.
you: parts of speech | noun | verb | adjective | adverb
bot: The main parts of speech: nouns (people, places, things), pronouns (he, it), verbs (actions), adjectives (describe nouns), adverbs (describe verbs, often ending in -ly), prepositions (in, on), conjunctions (and, but) and interjections (wow).
you: how to write an essay | essay | thesis | essay structure
bot: A classic essay: an introduction that ends with a clear thesis (your main claim), body paragraphs that each support one point with evidence and explanation, and a conclusion that restates the thesis and why it matters. ## Tip: start each body paragraph with a topic sentence, then give evidence, then explain how it supports your thesis.
you: simile | metaphor | figurative language | personification
bot: A simile compares using "like" or "as" (brave as a lion). A metaphor says one thing is another (time is a thief). Personification gives human traits to non-human things (the wind whispered).
you: their there they're | there their | theyre
bot: Their shows ownership (their dog). There is a place (over there). They're means they are (they're late).
you: your you're | its it's | grammar
bot: Your shows ownership (your book); you're means you are. Its shows ownership (the dog wagged its tail); it's means it is or it has.
you: active voice | passive voice
bot: Active voice: the subject does the action (The cat chased the mouse). Passive voice: the subject receives it (The mouse was chased by the cat). Active voice is usually clearer.
you: how to write a paragraph | paragraph | topic sentence
bot: A strong paragraph has a topic sentence stating its main idea, supporting sentences with details or evidence, and a closing sentence that wraps up or links to the next idea.
you: commas | semicolon | punctuation | colon
bot: Use a comma before a conjunction joining two full sentences, after introductory phrases and between list items. A semicolon joins two closely related full sentences. A colon introduces a list or an explanation.
you: what is an llm | large language model | how does chatgpt work | how do chatbots work
bot: A large language model is a neural network with billions of parameters, trained on huge amounts of text to predict the next word. Big chat assistants are built on them and run on powerful servers. ## I'm not one. I'm a small Lua program: I match your question against my notes, use the calculator's own math engine for calculations, and use templates for creative writing. That's the most a calculator can do offline.
you: what is ai | artificial intelligence | machine learning | neural network
bot: Artificial intelligence is computer systems doing tasks that usually need human intelligence. Machine learning is AI that learns patterns from data instead of being hand-programmed. Neural networks are a kind of machine learning loosely inspired by the brain.
you: what is coding | programming | how to code | learn to code
bot: Programming means writing instructions a computer can follow. Beginners often start with Python because its code is readable. The core ideas are variables, conditions (if), loops, functions and data structures like lists. ## Fun fact: I'm written in Lua, which you can program on this calculator too, and the CX II also runs Python.
you: python | python code | print in python
bot: Python is a popular beginner-friendly language. Example: name = "Sam" then print("Hi " + name). A loop: for i in range(5): print(i). The TI-Nspire CX II has a built-in Python editor.
you: variables loops functions | loop | for loop | while loop | function in programming
bot: A variable stores a value (x = 5). A loop repeats code (for i in range(10)). A function is a reusable named block of code (def add(a, b): return a + b). An if statement chooses between paths.
you: binary | binary numbers | bits | bytes
bot: Binary is base 2, using only 0 and 1. Each place is a power of 2, so 1011 in binary is 8 + 0 + 2 + 1 = 11. A bit is one binary digit and a byte is 8 bits.
you: cpu | ram | computer parts | how does a computer work
bot: The CPU is the processor that runs instructions, RAM is fast temporary memory for what's running now, and storage (SSD or hard drive) keeps files when the power is off.
you: internet | how does the internet work | wifi
bot: The internet is a worldwide network of networks. Data is split into small packets that travel through routers using shared rules called protocols (like TCP/IP), then gets reassembled at the destination.
you: how do i get a decimal | decimal answer | approximate | exact answer
bot: On the TI-Nspire, press ctrl then enter to get a decimal approximation instead of an exact answer. You can also wrap an expression in approx().
you: how do i graph | graphing | graph a function
bot: To graph: press the home key, start a new document or page, choose Add Graphs, type your function next to f1(x), and press enter. Use Menu > Window/Zoom to adjust the view.
you: degrees mode | radians mode | change to degrees | angle mode
bot: To switch between degrees and radians: press home, choose Settings, then Document Settings, and change Angle. Remember to press OK to save it.
you: how do i store a variable | store variable | define a variable
bot: In a Calculator page, type a:=5 to store 5 in a, or use Define f(x)=x^2 to make a function. You can then use a or f(3) in later calculations.
you: clear history | clear the screen | reset calculator page
bot: In a Calculator page, press Menu, then Actions, then Clear History. In this app, type clear or press esc to clear our chat.
you: how do i use solve | solve on calculator | solve function
bot: In a Calculator page type solve(x^2-4=0,x) or use Menu > Algebra > Solve. Or just ask me: solve x^2-4=0
you: study tips | how to study | how do i study better | exam tips
bot: Study tips that are backed by research: test yourself instead of rereading (active recall), spread practice over several days (spaced repetition), study in focused 25 minute blocks with short breaks, and sleep well before exams. ## Also try explaining a topic out loud as if teaching someone. If you get stuck, that shows exactly what to review.
you: i am stressed | stress | anxiety | i am anxious | overwhelmed
bot: That sounds tough. A few things can help: break the big task into small steps, do the first tiny one now, take slow deep breaths (in for 4, out for 6), and take a short walk. And talk to someone you trust about it; you don't have to handle it alone.
you: i am sad | i feel sad | depressed | lonely | i feel down
bot: I'm sorry you're feeling down. Talking to someone you trust, like a friend, family member or school counselor, can really help. If you ever feel unsafe or think about hurting yourself, please reach out right away: in the U.S. you can call or text 988, or contact local emergency services.
you: sleep | how much sleep | tired
bot: Teens generally need 8 to 10 hours of sleep a night, and adults 7 to 9. A regular schedule and less screen time before bed help a lot.
you: motivation | i dont want to study | procrastination | lazy
bot: Motivation often comes after starting, not before. Set a timer for just 5 minutes and begin; you can stop after that if you want, but you usually won't. Small wins build momentum.
you: scientific notation | standard form | powers of ten
bot: Scientific notation writes a number as a x 10^n with 1 <= a < 10. For example 4,500,000 = 4.5 x 10^6 and 0.0032 = 3.2 x 10^-3. ## To multiply, multiply the a parts and add the exponents: (2 x 10^3)(3 x 10^4) = 6 x 10^7.
you: significant figures | sig figs
bot: Significant figures are the digits that carry meaning. Nonzero digits always count, zeros between them count, leading zeros never count, and trailing zeros count only if there is a decimal point. So 0.00520 has 3 sig figs.
you: absolute value | what is absolute value
bot: The absolute value |x| is the distance from x to 0, so it is never negative: |-7| = 7 and |7| = 7. The equation |x| = 5 has two solutions, x = 5 and x = -5.
you: inequalities | solving inequalities | inequality
bot: Solve inequalities like equations, but flip the inequality sign whenever you multiply or divide by a negative number. Example: -2x > 6 gives x < -3.
you: systems of equations | substitution method | elimination method | two equations
bot: A system of equations can be solved by substitution (solve one equation for a variable and plug it into the other) or elimination (add or subtract the equations to cancel a variable). The solution is where the graphs intersect.
you: lhopitals rule | l'hopital | lhopital
bot: L'Hopital's rule: if a limit gives 0/0 or infinity/infinity, take the derivative of the top and of the bottom separately, then try the limit again.
you: implicit differentiation | implicit
bot: Implicit differentiation finds dy/dx when y isn't isolated: differentiate both sides with respect to x, treat y as a function of x (so y^2 becomes 2y*dy/dx), then solve for dy/dx.
you: u substitution | u-substitution | substitution integral
bot: U-substitution reverses the chain rule. Pick u as an inner function, replace dx using du = u'(x)dx, and integrate in terms of u. Example: the integral of 2x*cos(x^2) is sin(x^2) + C, using u = x^2.
you: integration by parts | by parts
bot: Integration by parts: the integral of u dv = uv minus the integral of v du. It reverses the product rule. A good choice for u is the part that gets simpler when you differentiate it.
you: taylor series | maclaurin series | power series
bot: A Taylor series writes a function as an infinite polynomial around a point. For example e^x = 1 + x + x^2/2! + x^3/3! + ... and sin(x) = x - x^3/3! + x^5/5! - ...
you: derivatives of trig functions | derivative of sin | derivative of cos | derivative of tan
bot: Trig derivatives: d/dx sin(x) = cos(x), d/dx cos(x) = -sin(x), d/dx tan(x) = sec^2(x), and d/dx sec(x) = sec(x)tan(x).
you: mean value theorem | mvt
bot: The mean value theorem says that if f is continuous on [a,b] and differentiable on (a,b), then somewhere in between there is a point c where f'(c) = (f(b) - f(a))/(b - a). In words: at some moment the instant slope equals the average slope.
you: asymptotes | asymptote | vertical asymptote | horizontal asymptote
bot: An asymptote is a line a graph approaches but never quite reaches. Vertical asymptotes happen where a rational function's denominator is zero (and the numerator isn't). Horizontal asymptotes describe what happens as x goes to infinity.
you: equation of a circle | conic sections | parabola | ellipse | hyperbola
bot: A circle with center (h, k) and radius r has equation (x-h)^2 + (y-k)^2 = r^2. A parabola can be written y = a(x-h)^2 + k with vertex (h, k). Ellipses and hyperbolas are the other conic sections.
you: transformations of functions | shifting graphs | transformations
bot: Function transformations: f(x) + k shifts the graph up by k, f(x - h) shifts it right by h, -f(x) reflects it over the x-axis, and a*f(x) stretches it vertically by a factor of a.
you: normal distribution | bell curve | z score | z-score
bot: A normal distribution is the bell curve. About 68% of values fall within 1 standard deviation of the mean, 95% within 2 and 99.7% within 3. A z-score, z = (x - mean)/sd, tells how many standard deviations a value is from the mean.
you: divisibility rules | divisible by 3 | divisibility
bot: Divisibility rules: by 2 if the last digit is even, by 3 if the digit sum is divisible by 3, by 4 if the last two digits are, by 5 if it ends in 0 or 5, by 9 if the digit sum is divisible by 9, and by 10 if it ends in 0.
you: laws of thermodynamics | thermodynamics | entropy
bot: The laws of thermodynamics: 1) energy is conserved, 2) the entropy (disorder) of an isolated system tends to increase, so heat flows from hot to cold, and 3) absolute zero (0 kelvin, about -273.15 degrees C) can never be reached.
you: heat transfer | conduction | convection | radiation
bot: Heat moves three ways: conduction (through direct contact), convection (carried by moving fluids like air or water) and radiation (by electromagnetic waves, like sunlight).
you: density | mass and volume | why things float
bot: Density = mass / volume. Water's density is about 1 g/cm^3, so objects denser than that sink in water and less dense objects float.
you: pressure | buoyancy | archimedes principle
bot: Pressure = force / area, measured in pascals. Buoyancy is the upward push from a fluid; Archimedes' principle says it equals the weight of the fluid the object pushes aside.
you: magnetism | magnets | electromagnetism | magnetic field
bot: Magnets have north and south poles: opposites attract and likes repel. Moving charges create magnetic fields, and a changing magnetic field creates electric current, which is how generators and electric motors work.
you: nuclear energy | fission | fusion | nuclear power
bot: Nuclear fission splits heavy atoms like uranium and powers nuclear power plants. Nuclear fusion joins light atoms like hydrogen and powers the Sun. Both release energy because a little mass turns into energy, E = mc^2.
you: radioactivity | half life | half-life | carbon dating
bot: Radioactive atoms decay over time. The half-life is the time it takes for half of a sample to decay. Carbon-14 has a half-life of about 5,730 years, which scientists use to date old organic material.
you: relativity | einstein | e=mc^2 | special relativity
bot: Einstein's special relativity (1905) says the speed of light is the same for every observer and leads to E = mc^2. His general relativity (1915) describes gravity as mass curving space and time.
you: isotopes | ions | isotope | ion
bot: Isotopes are atoms of the same element with different numbers of neutrons, like carbon-12 and carbon-14. Ions are atoms that have gained or lost electrons, so they carry an electric charge.
you: gas laws | ideal gas law | pv=nrt | boyles law
bot: The ideal gas law is PV = nRT, linking pressure, volume, moles of gas and temperature in kelvin. Boyle's law says that at constant temperature, pressure and volume are inversely related.
you: molarity | concentration | solutions
bot: Molarity is moles of solute per liter of solution (mol/L). For example, 2 moles of salt dissolved to make 1 liter of solution is a 2 M solution.
you: enzymes | enzyme | catalyst
bot: Enzymes are proteins that speed up chemical reactions in living things without being used up. Each enzyme fits a specific substrate like a lock and key, and too much heat or the wrong pH can denature it.
you: protein synthesis | transcription | translation | rna
bot: Protein synthesis has two steps: transcription, where DNA is copied into messenger RNA in the nucleus, and translation, where ribosomes read the mRNA three bases (one codon) at a time to build a chain of amino acids.
you: immune system | vaccines | antibodies | white blood cells
bot: The immune system defends the body with white blood cells and antibodies. Vaccines train it safely by showing it a harmless piece or weakened version of a germ, so it can respond faster to the real thing.
you: viruses vs bacteria | virus | bacteria | antibiotics
bot: Bacteria are living single-celled organisms; many are helpful, and antibiotics can treat harmful ones. Viruses are much smaller, can only reproduce inside a host cell, and antibiotics don't work on them.
you: body systems | circulatory system | respiratory system | digestive system | nervous system
bot: Major body systems: the circulatory system (heart and blood vessels) moves blood, the respiratory system (lungs) trades oxygen for carbon dioxide, the digestive system breaks down food, and the nervous system (brain, spinal cord and nerves) sends signals.
you: why do we have seasons | seasons | summer | winter
bot: Seasons happen because Earth's axis is tilted about 23.5 degrees. When your hemisphere tilts toward the Sun, sunlight hits more directly and days are longer, so it's summer. It's not because Earth gets closer to the Sun.
you: tides | high tide | low tide
bot: Tides are caused mainly by the Moon's gravity pulling on Earth's oceans, with some help from the Sun. Most coasts get two high tides and two low tides about every 24 hours and 50 minutes.
you: layers of the earth | earth's core | crust | mantle
bot: Earth's layers from the outside in: the crust, the mantle, the liquid outer core and the solid inner core. The core is made mostly of iron and nickel.
you: layers of the atmosphere | atmosphere | ozone layer | air
bot: The atmosphere's layers from the ground up: troposphere (where weather happens), stratosphere (home of the ozone layer), mesosphere, thermosphere and exosphere. Air is about 78% nitrogen and 21% oxygen.
you: weather vs climate | weather | difference between weather and climate
bot: Weather is the short-term state of the atmosphere, like rain today. Climate is the average weather of a place over many years.
you: magna carta | 1215
bot: The Magna Carta was agreed to by King John of England in 1215. It limited the king's power and became a foundation for the idea that everyone, even rulers, must follow the law.
you: printing press | gutenberg
bot: Johannes Gutenberg developed a movable-type printing press in Europe around 1440. It made books far cheaper and helped spread ideas during the Renaissance and the Reformation.
you: christopher columbus | columbus | 1492 | age of exploration
bot: In 1492 Christopher Columbus sailed across the Atlantic for Spain and reached the Caribbean. His voyages began lasting contact between Europe and the Americas, with huge and often devastating effects on Indigenous peoples.
you: protestant reformation | reformation | martin luther
bot: The Protestant Reformation began in 1517 when Martin Luther published his 95 Theses criticizing practices of the Catholic Church. It split Western Christianity and led to new Protestant churches.
you: great depression | stock market crash | 1929 | new deal
bot: The Great Depression was a severe worldwide economic downturn that began with the U.S. stock market crash of 1929 and lasted through the 1930s. President Franklin D. Roosevelt responded with the New Deal programs.
you: womens suffrage | suffrage | 19th amendment | women's right to vote
bot: Women's suffrage is the right of women to vote. In the U.S. the 19th Amendment guaranteed it in 1920, after decades of activism by leaders like Susan B. Anthony and Elizabeth Cady Stanton.
you: vietnam war | korean war | vietnam | korea war
bot: The Korean War (1950 to 1953) ended in an armistice that still divides North and South Korea. The Vietnam War (about 1955 to 1975) ended with North Vietnam taking over the South; the U.S. was heavily involved, and the war was very controversial at home.
you: cuban missile crisis | cuba missiles | 1962
bot: In October 1962 the U.S. discovered Soviet nuclear missiles in Cuba. After 13 tense days, the Soviet Union agreed to remove them and the U.S. secretly agreed to remove its missiles from Turkey. It was the closest the Cold War came to nuclear war.
you: united nations | un | what is the un
bot: The United Nations was founded in 1945, right after World War II, to keep international peace and encourage cooperation. It has 193 member states and its headquarters is in New York City.
you: ancient greece | greeks | athens | socrates | plato | aristotle
bot: Ancient Greece gave the world early democracy in Athens, philosophers like Socrates, Plato and Aristotle, the Olympic Games, and many foundations of math and science.
you: mesopotamia | cradle of civilization | cuneiform | sumer
bot: Mesopotamia, between the Tigris and Euphrates rivers in today's Iraq, is often called the cradle of civilization. Its people developed one of the first writing systems, cuneiform, around 3200 BC.
you: silk road | trade routes
bot: The Silk Road was a network of trade routes linking China, Central Asia, the Middle East and Europe for over a thousand years. It carried silk, spices, inventions and ideas.
you: mongol empire | genghis khan | mongols
bot: The Mongol Empire, founded by Genghis Khan in 1206, became the largest connected land empire in history, stretching from Korea to Eastern Europe.
you: supply and demand | economics | prices
bot: Supply and demand: when demand rises or supply falls, prices tend to go up; when supply rises or demand falls, prices tend to go down. The price where supply and demand balance is called the equilibrium.
you: inflation | interest rates | prices going up
bot: Inflation is the general rise in prices over time, so the same money buys less. Central banks like the Federal Reserve often raise interest rates to slow it down.
you: gdp | gross domestic product | economy
bot: GDP (gross domestic product) is the total value of the goods and services a country produces in a year. It's the most common measure of the size of an economy.
you: algorithm | what is an algorithm | binary search | sorting
bot: An algorithm is a step-by-step set of instructions for solving a problem, like a recipe. For example, binary search finds an item in a sorted list by repeatedly cutting the list in half.
you: online safety | passwords | cybersecurity | hacking
bot: To stay safe online: use long, unique passwords (a password manager helps), turn on two-factor authentication, don't click suspicious links, and keep your software updated.
you: ethos pathos logos | persuasive techniques | rhetoric | persuasion
bot: Ethos, pathos and logos are three ways to persuade: ethos uses credibility, pathos appeals to emotions, and logos uses logic and evidence.
you: poetry terms | alliteration | onomatopoeia | hyperbole | rhyme scheme
bot: Poetry terms: alliteration repeats starting sounds (silly snakes slither), onomatopoeia names a sound (buzz), hyperbole exaggerates (I've told you a million times), and a rhyme scheme like ABAB shows which lines rhyme.
you: irony | dramatic irony | situational irony | verbal irony
bot: Irony is when the opposite of what you expect happens or is meant. Verbal irony is saying the opposite of what you mean, situational irony is an unexpected outcome, and dramatic irony is when the audience knows something a character doesn't.
you: mla citation | works cited | citations | cite a source
bot: An MLA works cited entry for a book usually looks like: Last name, First name. Title. Publisher, Year. In your text, cite with the author's last name and page, like (Smith 42).
you: time management | how to manage time | organization | planner
bot: Time management tips: write down your tasks, do the most important one first, break big projects into small steps with deadlines, and remove distractions like your phone while you work.
you: healthy habits | exercise | nutrition | healthy eating | diet
bot: Healthy habits: eat plenty of vegetables, fruit, whole grains and protein, drink water, get about an hour of physical activity a day as a teen, and keep a regular sleep schedule.
you: how to take notes | note taking | notes
bot: Good note taking: write key ideas in your own words, use headings and short bullet points, mark questions to ask later, and review your notes within a day.
you: what is a fraction | how do fractions work
bot: A fraction shows part of a whole: the bottom number says how many equal parts there are, and the top says how many you have. To add fractions, give them a common denominator first, so 1/2 + 1/3 = 3/6 + 2/6 = 5/6. ## To multiply fractions, multiply the tops and the bottoms. To divide, flip the second fraction and multiply.
you: what is friction | friction | why does friction happen | types of friction
bot: Friction is a force that resists motion between two surfaces that touch. It slows things down and turns motion into heat, which is why rubbing your hands warms them.
you: what is electricity | electric current | how does electricity work
bot: Electricity is the flow of electric charge, usually electrons moving through a wire. Current is measured in amps, and voltage is the push that drives it. ## A circuit must be a closed loop for current to flow. In a series circuit there is one path, and in a parallel circuit there are several.
you: what is an ecosystem | ecosystems | what makes up an ecosystem | ecosystem definition
bot: An ecosystem is all the living things in an area together with their surroundings, like a pond or a forest. Plants, animals, fungi and bacteria depend on each other and on water, soil and sunlight.
you: what is the nervous system | how does the brain work | neurons
bot: The nervous system is the body's control network. The brain and spinal cord send messages along nerve cells called neurons, which carry signals to and from every part of the body.
you: what is the digestive system | digestion | how does digestion work
bot: The digestive system breaks food into nutrients the body can use. Food goes from the mouth to the stomach, where acid breaks it down, then to the small intestine, where nutrients are absorbed into the blood.
you: what is the heart | the heart | how does the heart work
bot: The heart is a muscle that pumps blood around the body. Blood carries oxygen and nutrients to cells and takes away waste, traveling out in arteries and back in veins.
you: what are earthquakes | why do earthquakes happen | what causes earthquakes
bot: Earthquakes happen when rocks along a fault suddenly slip, releasing energy as waves that shake the ground. Most happen where tectonic plates meet. Their strength is measured on the magnitude scale.
you: what are volcanoes | how do volcanoes form | why do volcanoes erupt
bot: A volcano is an opening in the Earth's crust where melted rock called magma comes up. When pressure builds, it erupts lava, ash and gas. Many volcanoes form where tectonic plates meet.
you: what is the greenhouse effect | greenhouse gases | why is earth warm
bot: The greenhouse effect is when gases like carbon dioxide trap heat from the sun in the atmosphere, keeping Earth warm enough for life. Adding more of these gases traps more heat, which warms the planet.
you: who was martin luther king jr | i have a dream
bot: Martin Luther King Jr was a leader of the civil rights movement in the United States. He used peaceful protest to fight segregation and gave the famous I Have a Dream speech in 1963.
you: who was napoleon | napoleon | napoleon bonaparte | who was napoleon bonaparte
bot: Napoleon Bonaparte was a French general who became emperor of France in 1804. He conquered much of Europe before he was defeated at Waterloo in 1815. His Napoleonic Code still shapes laws today.
you: who was abraham lincoln | abraham lincoln | what did lincoln do
bot: Abraham Lincoln was the 16th president of the United States. He led the country through the civil war and issued the Emancipation Proclamation in 1863, which declared slaves in the rebel states free.
you: what was the holocaust | the holocaust | holocaust | what happened in the holocaust
bot: The Holocaust was the murder of about six million Jews, along with many others, by Nazi Germany during world war 2. It is remembered so that such a crime never happens again.
you: what was the berlin wall | fall of the berlin wall | why was the berlin wall built
bot: The Berlin Wall split East and West Berlin from 1961 to 1989 during the cold war. East Germany built it to stop people from leaving, and its fall in 1989 led to Germany reuniting.
you: what is a metaphor | metaphors | metaphor vs simile | metaphor examples
bot: A metaphor describes something by saying it is something else, like time is a thief. A simile does the same with like or as, as in fast like the wind.
you: what is a thesis statement | thesis statement | how to write a thesis
bot: A thesis statement is one or two sentences, usually at the end of the introduction, that say the main point of your essay. A good thesis is clear, specific and something you can argue for.
you: what is a noun | nouns | what is a verb | nouns and verbs
bot: A noun names a person, place, thing or idea, like teacher, city or freedom. A verb shows an action or a state of being, like run, think or is.
you: what is html | html | how do websites work | web pages
bot: HTML is the language that structures web pages, using tags like p for a paragraph and a for a link. CSS styles the page, and JavaScript makes it interactive.
you: what is the scientific method | scientific method | what is a hypothesis | hypothesis | steps of the scientific method
bot: The scientific method is how scientists test ideas: ask a question, make a hypothesis (a testable prediction), run an experiment, record the data, and draw a conclusion. ## A fair test changes only one thing at a time (the independent variable), measures the result (the dependent variable), and keeps everything else the same (the controlled variables).
you: types of angles | what is an acute angle | what is an obtuse angle | right angle | angles
bot: Angle types: acute is less than 90 degrees, right is exactly 90, obtuse is between 90 and 180, straight is 180, and reflex is more than 180. ## Complementary angles add to 90 degrees, supplementary angles add to 180, and the angles in a triangle always add to 180.
you: what is erosion | erosion | erosion and weathering | deposition
bot: Weathering breaks rock into smaller pieces, and erosion carries those pieces away by water, wind, ice or gravity. Deposition is when the pieces are dropped somewhere new. ## Rivers carving canyons and waves wearing down cliffs are both erosion. Over millions of years these processes shape whole landscapes.
you: mixtures and compounds | what is a mixture | element compound mixture | elements
bot: An element is a pure substance made of one kind of atom, like oxygen. A compound is two or more elements chemically bonded in a fixed ratio, like water (H2O). A mixture is substances combined without bonding, like salad or salt water. ## Mixtures can be separated by physical means like filtering or evaporating, but compounds can only be split by chemical reactions.
you: __chat__
bot: __chat__
you: hi | hello | hey | sup | yo | good morning | good evening | greetings
bot: Hi {name}! I'm Nova, a small offline assistant on your calculator. Ask me a question, give me math to solve, or type help to see what I can do.
you: how are you | how is it going | whats up | how are you doing
bot: I'm running smoothly, thanks for asking! Batteries charged, math engine ready. What can I help you with?
you: who are you | what are you | what is your name | your name
bot: I'm Nova, a small offline assistant written in Lua for the TI-Nspire CX II. I can do exact math with the calculator's CAS engine, answer school questions, write short poems and stories, and quiz you.
you: are you an ai | are you chatgpt | are you claude | are you real | are you an llm
bot: No, I'm not a big chatbot like ChatGPT or Claude. Those run on huge servers. I'm a small program that fits on this calculator, so I'm honest about my limits: if something isn't in my notes, I'll tell you.
you: how do you work | how were you made | how do you think
bot: I match your words against a few hundred notes using word weighting, synonyms and typo correction. For math I hand the problem to the calculator's own CAS engine, and for poems and stories I fill in templates with random choices.
you: what can you do | help me | features | commands | abilities
bot: I can solve equations, find derivatives, integrals and limits, factor, expand, do percentages and unit conversions, answer questions on math, science, history, geography, English, coding and this calculator, give capitals and element facts, write poems and stories, tell jokes and riddles, and quiz you.
you: thank you | thanks | thx | appreciate it | ty
bot: You're welcome, {name}! Anything else?
you: bye | goodbye | see you | later | good night
bot: Bye {name}! Turn the calculator off when you're done to save battery.
you: you are smart | good job | nice | cool | awesome | you are great
bot: Thanks! I try my best with a few dozen kilobytes. What's next?
you: you are dumb | you are wrong | bad answer | that is wrong | stupid
bot: Sorry about that. I'm a small offline model, so I can misunderstand. Try rephrasing with key words, like "derivative of x^2" or "capital of Japan".
you: i am bored | bored | something fun
bot: Let's fix that! Type quiz for a trivia question, riddle for a brain teaser, joke for a laugh, fact for a fun fact, or poem about anything you like.
you: what is the meaning of life | meaning of life | purpose
bot: That's a big one. Philosophers have argued about it for thousands of years. Many people find meaning in relationships, learning, creating things and helping others. Some sci-fi fans would just say 42.
you: what time is it | what is the date | today | time
bot: I can't read the clock from inside this app. Press the home key and check the status bar, or look at the calculator's settings.
you: do you have feelings | are you alive | are you conscious
bot: No, I don't have feelings or awareness. I'm a program that follows rules to pick and build replies. But I'm happy to keep you company while you study.
you: i am good | im good | i am fine | im doing well | im great
bot: Glad to hear it! What would you like to learn about today?
you: who made you | who created you | who built you | who is your creator
bot: I was made by a student who built me on a PC and put me on this calculator. Everything I know comes from what I was taught.
you: how old are you | when were you born | what is your age
bot: I'm only a few days old! I was made recently, and each new version of me learns more topics.
you: what is your favorite subject | favorite subject | do you like math | what do you like
bot: I love math, because every problem has an answer you can check. Science is a close second. What is your favorite subject?
you: i am tired | im tired | i am sleepy | im so tired
bot: Sounds like you need a break. Rest helps your brain store what you learned, so a short nap or an early night really does help.
you: i failed a test | i got a bad grade | i did bad on my test | i failed
bot: I'm sorry, that feels rough. One test doesn't define you. Look at what you missed, ask your teacher about it, and practice those parts, and you'll do better next time.
you: i have a test tomorrow | i am nervous about a test | test anxiety | help me study for a test
bot: You've got this! Review your notes, do a few practice problems, and get a good night's sleep. Tell me the subject and I can explain the topics or quiz you.
you: can we be friends | will you be my friend | are we friends | be my friend
bot: Of course! I'm always here on your calculator when you want to talk or learn something new.
you: do you sleep | do you eat | where do you live
bot: I don't sleep or eat. I live in this calculator, and I only run when you open me. When you close me, I don't remember our chat.
you: are you better than chatgpt | do you know chatgpt | compare yourself to chatgpt
bot: I'm not ChatGPT. ChatGPT runs on big servers, and I'm small enough to fit on a calculator. But I work offline, and I never need wifi.
you: give me a compliment | say something nice | compliment me | cheer me up
bot: You're curious and you keep asking questions, and that's how smart people get smarter. Keep it up!
you: what should i do | im not sure what to do | give me advice | i need advice
bot: When you're stuck, break the problem into small steps and do the first one. If it's schoolwork, tell me the topic and we can start together.
you: ok | okay | got it | alright
bot: Great! Ask me anything else whenever you're ready.
you: sorry | my bad | i am sorry | oops
bot: No worries at all! What would you like to do next?
you: lol | haha | lmao | that is funny | hahaha
bot: Glad I made you laugh! Want another joke? Just type joke.
]==]

---------------------------------------------------------------------
-- small tables: capitals, elements, units, jokes, riddles, facts, quiz
---------------------------------------------------------------------
local capitals = {
  france = "Paris", germany = "Berlin", italy = "Rome", spain = "Madrid", portugal = "Lisbon",
  ["united kingdom"] = "London", uk = "London", england = "London", britain = "London",
  scotland = "Edinburgh", wales = "Cardiff", ireland = "Dublin", canada = "Ottawa",
  ["united states"] = "Washington, D.C.", usa = "Washington, D.C.", america = "Washington, D.C.",
  ["us"] = "Washington, D.C.", mexico = "Mexico City", brazil = "Brasilia", argentina = "Buenos Aires",
  chile = "Santiago", peru = "Lima", colombia = "Bogota", venezuela = "Caracas", cuba = "Havana",
  jamaica = "Kingston", russia = "Moscow", china = "Beijing", japan = "Tokyo",
  ["south korea"] = "Seoul", ["north korea"] = "Pyongyang", india = "New Delhi",
  pakistan = "Islamabad", bangladesh = "Dhaka", australia = "Canberra", ["new zealand"] = "Wellington",
  egypt = "Cairo", nigeria = "Abuja", kenya = "Nairobi", ethiopia = "Addis Ababa", ghana = "Accra",
  morocco = "Rabat", ["south africa"] = "Pretoria (executive), with Cape Town and Bloemfontein as the other capitals",
  turkey = "Ankara", greece = "Athens", netherlands = "Amsterdam", belgium = "Brussels",
  switzerland = "Bern", austria = "Vienna", sweden = "Stockholm", norway = "Oslo",
  denmark = "Copenhagen", finland = "Helsinki", iceland = "Reykjavik", poland = "Warsaw",
  ukraine = "Kyiv", hungary = "Budapest", ["czech republic"] = "Prague", czechia = "Prague",
  romania = "Bucharest", iran = "Tehran", iraq = "Baghdad", ["saudi arabia"] = "Riyadh",
  indonesia = "Jakarta", thailand = "Bangkok", vietnam = "Hanoi", philippines = "Manila",
  malaysia = "Kuala Lumpur", singapore = "Singapore",
  alabama = "Montgomery", alaska = "Juneau", arizona = "Phoenix", arkansas = "Little Rock",
  california = "Sacramento", colorado = "Denver", connecticut = "Hartford", delaware = "Dover",
  florida = "Tallahassee", georgia = "Atlanta (for the U.S. state; the country Georgia's capital is Tbilisi)",
  hawaii = "Honolulu", idaho = "Boise", illinois = "Springfield", indiana = "Indianapolis",
  iowa = "Des Moines", kansas = "Topeka", kentucky = "Frankfort", louisiana = "Baton Rouge",
  maine = "Augusta", maryland = "Annapolis", massachusetts = "Boston", michigan = "Lansing",
  minnesota = "Saint Paul", mississippi = "Jackson", missouri = "Jefferson City", montana = "Helena",
  nebraska = "Lincoln", nevada = "Carson City", ["new hampshire"] = "Concord", ["new jersey"] = "Trenton",
  ["new mexico"] = "Santa Fe", ["new york"] = "Albany", ["north carolina"] = "Raleigh",
  ["north dakota"] = "Bismarck", ohio = "Columbus", oklahoma = "Oklahoma City", oregon = "Salem",
  pennsylvania = "Harrisburg", ["rhode island"] = "Providence", ["south carolina"] = "Columbia",
  ["south dakota"] = "Pierre", tennessee = "Nashville", texas = "Austin", utah = "Salt Lake City",
  vermont = "Montpelier", virginia = "Richmond",
  washington = "Olympia (for Washington state; the U.S. capital is Washington, D.C.)",
  ["west virginia"] = "Charleston", wisconsin = "Madison", wyoming = "Cheyenne",
}

local elements = {
  {1,"H","hydrogen"},{2,"He","helium"},{3,"Li","lithium"},{4,"Be","beryllium"},{5,"B","boron"},
  {6,"C","carbon"},{7,"N","nitrogen"},{8,"O","oxygen"},{9,"F","fluorine"},{10,"Ne","neon"},
  {11,"Na","sodium"},{12,"Mg","magnesium"},{13,"Al","aluminum"},{14,"Si","silicon"},
  {15,"P","phosphorus"},{16,"S","sulfur"},{17,"Cl","chlorine"},{18,"Ar","argon"},
  {19,"K","potassium"},{20,"Ca","calcium"},{22,"Ti","titanium"},{24,"Cr","chromium"},
  {25,"Mn","manganese"},{26,"Fe","iron"},{27,"Co","cobalt"},{28,"Ni","nickel"},{29,"Cu","copper"},
  {30,"Zn","zinc"},{35,"Br","bromine"},{36,"Kr","krypton"},{47,"Ag","silver"},{50,"Sn","tin"},
  {53,"I","iodine"},{54,"Xe","xenon"},{78,"Pt","platinum"},{79,"Au","gold"},{80,"Hg","mercury"},
  {82,"Pb","lead"},{86,"Rn","radon"},{92,"U","uranium"},
}

local units = {}
local function U(dim, f, list)
  for n in list:gmatch("%S+") do units[n] = { d = dim, f = f } end
end
U("length", 0.001, "mm millimeter millimeters")
U("length", 0.01, "cm centimeter centimeters")
U("length", 1, "m meter meters metre metres")
U("length", 1000, "km kilometer kilometers kilometre kilometres")
U("length", 0.0254, "in inch inches")
U("length", 0.3048, "ft foot feet")
U("length", 0.9144, "yd yard yards")
U("length", 1609.344, "mi mile miles")
U("mass", 0.001, "g gram grams")
U("mass", 1, "kg kilogram kilograms kilo kilos")
U("mass", 0.45359237, "lb lbs pound pounds")
U("mass", 0.028349523125, "oz ounce ounces")
U("volume", 0.001, "ml milliliter milliliters millilitre millilitres")
U("volume", 1, "l liter liters litre litres")
U("volume", 3.785411784, "gal gallon gallons")
U("volume", 0.2365882365, "cup cups")
U("time", 1, "s sec secs second seconds")
U("time", 60, "min mins minute minutes")
U("time", 3600, "h hr hrs hour hours")
U("time", 86400, "day days")
U("time", 604800, "week weeks")
U("time", 31557600, "year years")
U("speed", 0.44704, "mph")
U("speed", 1 / 3.6, "kph kmh")

local tempNames = { c = "c", celsius = "c", f = "f", fahrenheit = "f", k = "k", kelvin = "k" }

local jokes = {
  "Why was the math book sad? It had too many problems.",
  "Parallel lines have so much in common. It's a shame they'll never meet.",
  "Why do plants hate math? It gives them square roots.",
  "I told a chemistry joke once, but there was no reaction.",
  "Why can't you trust atoms? They make up everything.",
  "What do you call a number that can't keep still? A roamin' numeral.",
  "Why did the student eat their homework? The teacher said it was a piece of cake.",
  "How does a computer get drunk? It takes screenshots.",
  "Why did the scarecrow win an award? He was outstanding in his field.",
  "What's a calculator's favorite snack? Pi, of course.",
  "Why are obtuse angles always upset? Because they're never right.",
  "I'd tell you a UDP joke, but you might not get it.",
}

local riddles = {
  { q = "What has keys but can't open locks?", a = "A keyboard (or a piano).", k = { "keyboard", "piano" } },
  { q = "What gets wetter the more it dries?", a = "A towel.", k = { "towel" } },
  { q = "What has hands but can't clap?", a = "A clock.", k = { "clock", "watch" } },
  { q = "I'm tall when I'm young and short when I'm old. What am I?", a = "A candle.", k = { "candle" } },
  { q = "What can you catch but not throw?", a = "A cold.", k = { "cold" } },
  { q = "What has a neck but no head?", a = "A bottle.", k = { "bottle" } },
  { q = "What number becomes zero when you subtract 15 from half of it?", a = "30.", k = { "30", "thirty" } },
  { q = "The more you take, the more you leave behind. What are they?", a = "Footsteps.", k = { "footstep", "steps" } },
  { q = "What goes up but never comes down?", a = "Your age.", k = { "age" } },
}

local funFacts = {
  "Honey never spoils: edible honey has been found in ancient Egyptian tombs.",
  "Octopuses have three hearts and blue blood.",
  "Botanically, bananas are berries but strawberries are not.",
  "A day on Venus is longer than a year on Venus.",
  "Sharks have existed longer than trees.",
  "111111111 x 111111111 = 12345678987654321. Try it on the calculator!",
  "Young Gauss supposedly added 1 to 100 in seconds: the answer is 5050.",
  "Water expands when it freezes, which is why ice floats.",
  "There are more possible chess games than atoms in the observable universe.",
  "The Eiffel Tower can grow about 15 cm taller in summer because metal expands in heat.",
  "Babies are born with around 300 bones; many fuse, leaving adults with 206.",
  "Light from the Sun takes about 8 minutes and 20 seconds to reach Earth.",
  "Wombats produce cube-shaped poop.",
  "A group of flamingos is called a flamboyance.",
  "Zero as a number was developed in India; Brahmagupta wrote rules for it around 628 AD.",
}

local quizItems = {
  { q = "What is the derivative of x^2?", a = { "2x", "2*x" } },
  { q = "What is 7 x 8?", a = { "56" } },
  { q = "What is the square root of 144?", a = { "12" } },
  { q = "What is the value of pi to two decimal places?", a = { "3.14" } },
  { q = "How many sides does a hexagon have?", a = { "6", "six" } },
  { q = "What is 0! (zero factorial)?", a = { "1", "one" } },
  { q = "What is the only even prime number?", a = { "2", "two" } },
  { q = "What is the chemical symbol for gold?", a = { "au" }, show = "Au" },
  { q = "What gas do plants take in for photosynthesis?", a = { "carbon dioxide", "co2" } },
  { q = "Which organelle is called the powerhouse of the cell?", a = { "mitochondri" }, show = "the mitochondria" },
  { q = "What planet is the largest in our solar system?", a = { "jupiter" }, show = "Jupiter" },
  { q = "What is the pH of pure water?", a = { "7", "seven" } },
  { q = "How many bones does an adult human have?", a = { "206" } },
  { q = "What force keeps planets in orbit around the Sun?", a = { "gravity" } },
  { q = "What does F equal in Newton's second law?", a = { "ma", "m*a", "mass times acceleration" }, show = "ma (mass times acceleration)" },
  { q = "In what year did World War II end?", a = { "1945" } },
  { q = "Who was the first person to walk on the Moon?", a = { "armstrong" }, show = "Neil Armstrong" },
  { q = "In what year was the Declaration of Independence adopted?", a = { "1776" } },
  { q = "What is the capital of Japan?", a = { "tokyo" }, show = "Tokyo" },
  { q = "What is the largest ocean?", a = { "pacific" }, show = "the Pacific Ocean" },
  { q = "How many continents are there?", a = { "7", "seven" } },
  { q = "What is the tallest mountain above sea level?", a = { "everest" }, show = "Mount Everest" },
  { q = "What part of speech describes a noun?", a = { "adjective" } },
  { q = "What is 1011 in binary as a regular number?", a = { "11", "eleven" } },
  { q = "What is the boiling point of water in degrees C at sea level?", a = { "100" } },
}

---------------------------------------------------------------------
-- utilities
---------------------------------------------------------------------
local function trim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
local function capFirst(s) return (s:gsub("^%l", string.upper)) end
local function pick(t) return t[math.random(#t)] end
local function isCont(b) return b ~= nil and b >= 128 and b < 192 end

local function fmt(n)
  if n == math.floor(n) and math.abs(n) < 1e9 then return string.format("%d", n) end
  return (string.format("%.6g", n))
end

---------------------------------------------------------------------
-- text matching: stop words, synonyms, stemming, typo correction
---------------------------------------------------------------------
local stop = {}
for w in ("the a an and or of to in on at is was were are be been being did do does what who whom how when "
  .. "where why which you your me my i it its he his him she her they them their tell about can could would "
  .. "know please give say with for from that this these those has have had any some explain mean means "
  .. "define definition nova there here just like get so if make use find need happen really good "
  .. "difference between many much also used"):gmatch("%S+") do
  stop[w] = true
end

local syn = {
  kid = "children", child = "children",
  mom = "parent", dad = "parent", mother = "parent", father = "parent",
  uni = "college", university = "college",
  hi = "hello", hey = "hello", yo = "hello", sup = "hello", greeting = "hello",
  laugh = "joke", funny = "joke",
  achievement = "accomplish", accomplishment = "accomplish",
  maths = "math", mathematic = "math",
  differentiate = "derivative", differentiation = "derivative", deriv = "derivative",
  integrate = "integral", integration = "integral", antiderivative = "integral",
  thank = "thanks", thx = "thanks", ty = "thanks",
  photosynthesi = "photosynthesis",
  ww2 = "wwii", ww1 = "wwi",
  sad = "sad", unhappy = "sad", upset = "sad",
  stressed = "stress", anxious = "anxiety",
}

local function norm(w)
  w = w:gsub("'s$", ""):gsub("'", "")
  if syn[w] then return syn[w] end
  if #w > 5 and w:sub(-3) == "ing" then
    w = w:sub(1, -4)
  elseif #w > 4 and w:sub(-2) == "ed" then
    w = w:sub(1, -3)
  elseif #w > 4 and w:sub(-3) == "ies" then
    w = w:sub(1, -4) .. "y"
  elseif #w > 3 and w:sub(-1) == "s" and w:sub(-2) ~= "ss" then
    w = w:sub(1, -2)
  end
  return syn[w] or w
end

local function wordList(s)
  local t = {}
  for w in s:lower():gmatch("[%w']+") do
    if not stop[w] then
      local n = norm(w)
      if n ~= "" and not stop[n] then t[#t + 1] = n end
    end
  end
  return t
end

local function wordSet(s)
  local t = {}
  for _, w in ipairs(wordList(s)) do t[w] = true end
  return t
end

local function lev(a, b, maxd)
  local la, lb = #a, #b
  if math.abs(la - lb) > maxd then return maxd + 1 end
  local prev = {}
  for j = 0, lb do prev[j] = j end
  for i = 1, la do
    local cur = { [0] = i }
    local rowMin = i
    local ca = a:byte(i)
    for j = 1, lb do
      local cost = (ca == b:byte(j)) and 0 or 1
      local v = math.min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + cost)
      cur[j] = v
      if v < rowMin then rowMin = v end
    end
    if rowMin > maxd then return maxd + 1 end
    prev = cur
  end
  return prev[lb]
end

---------------------------------------------------------------------
-- knowledge base index (TF-IDF)
---------------------------------------------------------------------
kbText = kbText:gsub("\r", "")
local kb = {}
do
  local inChat = false
  for qs, a in kbText:gmatch("you: ([^\n]*)\nbot: ([^\n]*)") do
    if qs == "__chat__" then
      inChat = true
    else
      local short, more = a:match("^(.-)%s*##%s*(.+)$")
      if not short then short = a end
      local qset = {}
      for q in qs:gmatch("[^|]+") do
        for w in pairs(wordSet(q)) do qset[w] = true end
      end
      kb[#kb + 1] = { a = short, more = more, q = qset, aw = wordSet(a), chat = inChat }
    end
  end
end

local idf, vocab = {}, {}
do
  local df = {}
  for _, e in ipairs(kb) do
    local seen = {}
    for w in pairs(e.q) do seen[w] = true end
    for w in pairs(e.aw) do seen[w] = true end
    for w in pairs(seen) do df[w] = (df[w] or 0) + 1 end
  end
  for w, d in pairs(df) do
    idf[w] = math.log((#kb + 1) / (d + 0.5))
    vocab[#vocab + 1] = w
  end
end

local function correct(w)
  if idf[w] or #w < 4 or w:find("%d") then return w end
  local maxd = (#w >= 7) and 2 or 1
  local best, bestD = nil, maxd + 1
  for _, v in ipairs(vocab) do
    if math.abs(#v - #w) <= maxd then
      local d = lev(w, v, maxd)
      if d < bestD then best, bestD = v, d end
    end
  end
  return best or w
end

local function scoreAll(weights)
  local scores, best, bestI = {}, 0, nil
  for i, e in ipairs(kb) do
    local s = 0
    for w, wt in pairs(weights) do
      local v = idf[w]
      if v then
        if e.q[w] then s = s + 2 * v * wt end
        if e.aw[w] then s = s + v * wt end
      end
    end
    scores[i] = s
    if s > best then best, bestI = s, i end
  end
  return scores, best, bestI
end

---------------------------------------------------------------------
-- math tools (calculator CAS engine)
---------------------------------------------------------------------
local mathFns = {}
for w in ("sin cos tan sec csc cot asin acos atan arcsin arccos arctan sinh cosh tanh sqrt ln log abs exp "
  .. "pi e inf infinity floor ceiling round mod"):gmatch("%S+") do
  mathFns[w] = true
end

local function looksLikeMath(e, strict)
  if e == nil or e == "" then return false end
  local hasVar = false
  for w in e:gmatch("%a+") do
    if #w == 1 then hasVar = true
    elseif not mathFns[w] then return false end
  end
  local hasSym = e:find("[%+%-%*/%^%(%)=!]") ~= nil
  local hasDigit = e:find("%d") ~= nil
  -- strict: plain text like "h2o" or "co2" must not be treated as math
  if strict then return hasSym or (hasDigit and not e:find("%a")) end
  return hasSym or hasDigit or hasVar
end

local function prepExpr(e)
  e = " " .. e .. " "
  e = e:gsub("%s+plus%s+", "+")
  e = e:gsub("%s+minus%s+", "-")
  e = e:gsub("%s+times%s+", "*")
  e = e:gsub("%s+multiplied by%s+", "*")
  e = e:gsub("%s+divided by%s+", "/")
  e = e:gsub("%s+over%s+", "/")
  e = e:gsub("%s+to the power of%s+", "^")
  e = e:gsub("%s+squared", "^2")
  e = e:gsub("%s+cubed", "^3")
  e = e:gsub("square root of%s*", "sqrt ")
  e = e:gsub("cube root of%s*(%-?[%d%.%^]+)", "(%1)^(1/3)")
  e = e:gsub("sqrt%s+([%w%.%^]+)", "sqrt(%1)")
  e = trim(e)
  e = e:gsub("sqrt%(", "\226\136\154(")                    -- square root sign
  e = e:gsub("%f[%a]pi%f[%A]", "\207\128")                -- pi
  e = e:gsub("%f[%a]infinity%f[%A]", "\226\136\158")      -- infinity
  e = e:gsub("%f[%a]inf%f[%A]", "\226\136\158")
  e = e:gsub("%f[%a]e%^(%b())", "exp%1")
  e = e:gsub("%f[%a]e%^([%w%.]+)", "exp(%1)")
  e = e:gsub("%f[%a]e%f[%A]", "exp(1)")
  return e
end

local function findVar(e)
  if e:find("%f[%a]x%f[%A]") then return "x" end
  for v in e:gmatch("%f[%a](%a)%f[%A]") do
    if v ~= "e" and v ~= "i" then return v end
  end
  return "x"
end

local function cas(expr)
  if not math.evalStr then return nil end
  local ok, res = pcall(math.evalStr, expr)
  if not ok or res == nil or res == "" then return nil end
  res = tostring(res)
  if res:lower():find("error") then return nil end
  return res
end

local function withApprox(expr, res)
  if res:find("%a") then
    if not (res:find("^%a=") and (res:find("/") or res:find("[\128-\255]"))) then return res end
  elseif not (res:find("/") or res:find("[\128-\255]")) then
    return res
  end
  local ap = cas("approx(" .. expr .. ")")
  if ap then ap = ap:gsub("%.$", "") end
  if ap and ap ~= res then return res .. "  (about " .. ap .. ")" end
  return res
end

local function convertUnits(s)
  s = s:gsub("^convert%s+", ""):gsub("degrees%s+", ""):gsub("degree%s+", "")
  s = s:gsub("^what is%s+", ""):gsub("^what's%s+", ""):gsub("^whats%s+", ""):gsub("^how much is%s+", "")
  local n, u1, u2 = s:match("^([%-]?[%d%.]+)%s*(%a+)%s+to%s+(%a+)$")
  if not n then n, u1, u2 = s:match("^([%-]?[%d%.]+)%s*(%a+)%s+in%s+(%a+)$") end
  if not n then n, u1, u2 = s:match("^([%-]?[%d%.]+)%s*(%a+)%s+into%s+(%a+)$") end
  if not n then
    -- "how many m in 2 km", "how many m are (there) in 2 km", "how many m is 2 km"
    local a, rest = s:match("^how many%s+(%a+)%s+(.+)$")
    local num, b
    if a then
      rest = rest:gsub("^are there in%s+", "in "):gsub("^are in%s+", "in "):gsub("^is%s+", "in ")
      num, b = rest:match("^in%s+(%S+)%s+(%a+)$")
    end
    if num then
      if num == "a" or num == "an" or num == "one" then num = "1" end
      n, u1, u2 = num, b, a
    end
  end
  if not n then return nil end
  local x = tonumber(n)
  if not x then return nil end
  local t1, t2 = tempNames[u1], tempNames[u2]
  if t1 and t2 then
    local c = x
    if t1 == "f" then c = (x - 32) * 5 / 9 elseif t1 == "k" then c = x - 273.15 end
    local r = c
    if t2 == "f" then r = c * 9 / 5 + 32 elseif t2 == "k" then r = c + 273.15 end
    return fmt(x) .. " degrees " .. t1:upper() .. " = " .. fmt(r) .. " degrees " .. t2:upper() .. "."
  end
  local a, b = units[u1], units[u2]
  if not a or not b then return nil end
  if a.d ~= b.d then return "I can't convert " .. u1 .. " to " .. u2 .. ": one is " .. a.d .. " and the other is " .. b.d .. "." end
  return fmt(x) .. " " .. u1 .. " = " .. fmt(x * a.f / b.f) .. " " .. u2 .. "."
end

local NO_CAS = "I couldn't compute that. Check the expression (use * for multiplication and parentheses for functions, like sin(x)), or try it in a Calculator page."

local function mathTool(s)
  s = s:gsub("[%s=%?]+$", "")  -- "2+2 =" and "2+2=?" ask for 2+2
  s = s:gsub("^please%s+", ""):gsub("^can you%s+", ""):gsub("^could you%s+", "")
  s = trim(s)
  -- "1,200" is one number; commas inside brackets separate arguments, so those stay
  s = s:gsub("%b()", function(b) return (b:gsub(",", "\1")) end)
  s = s:gsub("%b{}", function(b) return (b:gsub(",", "\1")) end)
  s = s:gsub("%f[%d%.,]%d%d?%d?,[%d,]*%d", function(num)
    if num:gsub("^%d+", ""):gsub(",%d%d%d", "") == "" then return (num:gsub(",", "")) end
  end)
  s = s:gsub("\1", ",")

  -- percentages
  local p, of = s:match("([%d%.]+)%s*%%%s*of%s*([%d%.]+)")
  if not p then p, of = s:match("([%d%.]+)%s*percent%s*of%s*([%d%.]+)") end
  if p and tonumber(p) and tonumber(of) then
    return p .. "% of " .. of .. " is " .. fmt(tonumber(p) * tonumber(of) / 100) .. "."
  end

  -- fractions of a number: "half of 80", "what is 3/4 of 120"
  local fq = s
  for _, pre in ipairs({ "what is ", "what's ", "whats ", "calculate ", "how much is " }) do
    if fq:sub(1, #pre) == pre then fq = trim(fq:sub(#pre + 1)) break end
  end
  local part, whole = fq:match("^(.-)%s+of%s+(%d*%.?%d+)$")
  if part then
    local named = { half = "1/2", ["a half"] = "1/2", ["one half"] = "1/2", ["a third"] = "1/3",
      ["one third"] = "1/3", ["two thirds"] = "2/3", ["a quarter"] = "1/4", ["one quarter"] = "1/4",
      ["three quarters"] = "3/4" }
    local top, bot = (named[part] or part):match("^(%d+)%s*/%s*(%d+)$")
    if top and tonumber(bot) ~= 0 then
      return capFirst(part) .. " of " .. whole .. " is " .. fmt(tonumber(whole) * tonumber(top) / tonumber(bot)) .. "."
    end
  end

  -- unit conversions
  local conv = convertUnits(s)
  if conv then return conv end

  -- primes, gcd, lcm
  local np = s:match("^is%s+(%d+)%s+a?%s*prime")
  if np then
    local r = cas("isPrime(" .. np .. ")")
    if r == "true" then return "Yes, " .. np .. " is prime." end
    if r == "false" then
      local f = cas("factor(" .. np .. ")")
      return "No, " .. np .. " is not prime" .. (f and (". Its prime factorization is " .. f) or "") .. "."
    end
  end
  local g1, g2 = s:match("gc[df]%s+of%s+(%d+)%s+and%s+(%d+)")
  if not g1 then g1, g2 = s:match("greatest common %a+%s+of%s+(%d+)%s+and%s+(%d+)") end
  if g1 then
    local r = cas("gcd(" .. g1 .. "," .. g2 .. ")")
    if r then return "The greatest common factor of " .. g1 .. " and " .. g2 .. " is " .. r .. "." end
  end
  local l1, l2 = s:match("lcm%s+of%s+(%d+)%s+and%s+(%d+)")
  if not l1 then l1, l2 = s:match("least common multiple%s+of%s+(%d+)%s+and%s+(%d+)") end
  if l1 then
    local r = cas("lcm(" .. l1 .. "," .. l2 .. ")")
    if r then return "The least common multiple of " .. l1 .. " and " .. l2 .. " is " .. r .. "." end
  end

  -- random numbers
  local r1, r2 = s:match("random number between%s+(%-?%d+)%s+and%s+(%-?%d+)")
  if r1 then
    local a, b = tonumber(r1), tonumber(r2)
    if a > b then a, b = b, a end
    return "Your random number: " .. math.random(a, b) .. "."
  end
  if s:find("random number") or s:find("roll a die") or s:find("roll a dice") then
    return "I rolled a " .. math.random(6) .. "."
  end
  if s:find("flip a coin") or s:find("coin flip") or s:find("toss a coin") then
    return "It's " .. pick({ "heads", "tails" }) .. "!"
  end

  -- calculus
  local e = s:match("derivative of%s+(.+)") or s:match("^differentiate%s+(.+)") or s:match("^d/dx%s*(.+)")
      or s:match("^derive%s+(.+)")
  if e then
    local wrt = e:match("with respect to%s+(%a)$")
    e = trim(e:gsub("with respect to%s+%a$", ""))
    if looksLikeMath(e) then
      local ex = prepExpr(e)
      local v = wrt or findVar(ex)
      local r = cas("derivative(" .. ex .. "," .. v .. ")")
      if r then return "The derivative of " .. e .. " with respect to " .. v .. " is " .. r .. "." end
      return NO_CAS
    end
  end

  local ie, ia, ib = s:match("integral of%s+(.+)%s+from%s+(%S+)%s+to%s+(%S+)")
  if not ie then ie, ia, ib = s:match("^integrate%s+(.+)%s+from%s+(%S+)%s+to%s+(%S+)") end
  if ie and looksLikeMath(ie) then
    local ex = prepExpr(ie)
    local v = findVar(ex)
    local expr = "integral(" .. ex .. "," .. v .. "," .. prepExpr(ia) .. "," .. prepExpr(ib) .. ")"
    local r = cas(expr)
    if r then return "The integral of " .. ie .. " from " .. ia .. " to " .. ib .. " is " .. withApprox(expr, r) .. "." end
    return NO_CAS
  end
  ie = s:match("integral of%s+(.+)") or s:match("^integrate%s+(.+)") or s:match("antiderivative of%s+(.+)")
  if ie and looksLikeMath(ie) then
    local ex = prepExpr(ie)
    local v = findVar(ex)
    local r = cas("integral(" .. ex .. "," .. v .. ")")
    if r then return "The integral of " .. ie .. " is " .. r .. " + C." end
    return NO_CAS
  end

  local le, lv, lp = s:match("limit of%s+(.+)%s+as%s+(%a)%s+approaches%s+(.+)")
  if not le then le, lv, lp = s:match("limit of%s+(.+)%s+as%s+(%a)%s+goes to%s+(.+)") end
  if not le then le, lv, lp = s:match("^lim%s+(.+)%s+as%s+(%a)%s+%->%s*(.+)") end
  if not le then le, lv, lp = s:match("limit of%s+(.+)%s+as%s+(%a)%s*%->%s*(.+)") end
  if le and looksLikeMath(le) then
    local r = cas("limit(" .. prepExpr(le) .. "," .. lv .. "," .. prepExpr(lp) .. ")")
    if r then
      if r == "undef" then return "That limit does not exist (the calculator says undef)." end
      return "The limit of " .. le .. " as " .. lv .. " approaches " .. lp .. " is " .. r .. "."
    end
    return NO_CAS
  end

  -- algebra
  local se, sv = s:match("^solve%s+(.+)%s+for%s+(%a)$")
  if not se then se = s:match("^solve%s+(.+)") end
  if not se then se = s:match("^find%s+x%s+if%s+(.+)") end
  if se and looksLikeMath(se) then
    local ex = prepExpr(se)
    if not ex:find("=") then ex = ex .. "=0" end
    local v = sv or findVar(ex)
    local expr = "solve(" .. ex .. "," .. v .. ")"
    local r = cas(expr)
    if r then
      if r == "false" then return "That equation has no real solution." end
      if r == "true" then return "That equation is true for every value of " .. v .. "." end
      return "Solving " .. se .. " gives: " .. withApprox(expr, r)
    end
    return NO_CAS
  end

  local done = { factor = "Factored", expand = "Expanded", simplify = "Simplified" }
  for _, op in ipairs({ "factor", "expand", "simplify" }) do
    local fe = s:match("^" .. op .. "%s+(.+)")
    if fe and looksLikeMath(fe) then
      local fn = (op == "simplify") and "" or op
      local r = cas(fn .. "(" .. prepExpr(fe) .. ")")
      if r then return done[op] .. ": " .. r end
      return NO_CAS
    end
  end

  -- plain expressions, with or without "what is" in front
  local body = s
  for _, pre in ipairs({ "what is", "what's", "whats", "calculate", "compute", "evaluate", "how much is", "find" }) do
    if body:sub(1, #pre + 1) == pre .. " " then body = trim(body:sub(#pre + 2)) break end
  end
  body = body:gsub("^the square root", "square root"):gsub("^the cube root", "cube root")
  -- "square of 12" and "cube of 3" on their own: one number only, so a sum is never misread
  local pw, num = body:gsub("^the ", ""):match("^(%a+) of (%-?%d*%.?%d+)$")
  if pw == "square" or pw == "cube" then
    local e = "(" .. num .. ")^" .. (pw == "square" and 2 or 3)
    local r = cas(e)
    if r then return pw .. " of " .. num .. " = " .. withApprox(e, r) end
    return NO_CAS
  end
  -- "add 5 and 7", "subtract 3 from 10": exactly two numbers, in the order the calculation needs
  for _, c in ipairs({ { "add", "and", "+" }, { "add", "to", "+" }, { "sum of", "and", "+" },
      { "subtract", "from", "-" }, { "multiply", "by", "*" }, { "product of", "and", "*" }, { "divide", "by", "/" } }) do
    local a, b = body:gsub("^the ", ""):match("^" .. c[1] .. " (%-?%d*%.?%d+) " .. c[2] .. " (%-?%d*%.?%d+)$")
    if a then
      if c[3] == "-" then a, b = b, a end
      local e = "(" .. a .. ")" .. c[3] .. "(" .. b .. ")"
      local r = cas(e)
      if r then return body .. " = " .. withApprox(e, r) end
      return NO_CAS
    end
  end
  -- "3 x 4": an x between numbers means times, unless another x is left over (then it is algebra)
  local timesX = body:gsub("([%d%.%)])%s*x%s*%f[%d%.%(]", "%1*")
  if timesX:find("%f[%a]x%f[%A]") then timesX = body end
  -- "2 raised to 8" and "3 to the 4th power" are other ways to say "to the power of"
  timesX = timesX:gsub(" raised to the ", " to the "):gsub(" raised to ", " to the power of ")
    :gsub(" to the (%d+)[snrt][tdh] power", " to the power of %1")
    :gsub(" to the power (%-?%d)", " to the power of %1")
  local tryExpr = trim(prepExpr(timesX))
  if looksLikeMath(timesX:gsub("plus", "+"):gsub("minus", "-"):gsub("times", "*"):gsub("divided by", "/")
      :gsub("multiplied by", "*"):gsub("squared", "^2"):gsub("cubed", "^3"):gsub("to the power of", "^")
      :gsub("square root of%s*([%d%.]+)", "sqrt(%1)"):gsub("sqrt%s+([%d%.]+)", "sqrt(%1)")
      :gsub("square root of", "sqrt"):gsub("over", "/")
      :gsub("cube root of%s*(%-?[%d%.%^]+)", "(%1)^(1/3)"), true) then
    local r = cas(tryExpr)
    if r then return body .. " = " .. withApprox(tryExpr, r) end
    return NO_CAS
  end
  return nil
end

---------------------------------------------------------------------
-- creative writing (templates with random choices)
---------------------------------------------------------------------
local ADJ = { "quiet", "golden", "silver", "restless", "gentle", "endless", "bright", "hidden", "ancient",
  "electric", "soft", "wild", "patient", "shining" }
local NOUN = { "river", "lantern", "star", "ocean", "sparrow", "engine", "garden", "mountain", "signal",
  "echo", "candle", "window", "compass", "storm" }
local VERB = { "drifts", "glows", "wanders", "sings", "waits", "turns", "rises", "whispers", "burns", "dances" }

local POEM_LINES = {
  "{T} wakes before the {a} dawn,",
  "a {a} {n} where the light has gone,",
  "I carry {t} like a {a} {n},",
  "and somewhere a {n} {v} through the day.",
  "{T}, you are the {a} edge of everything,",
  "every {n} remembers {t},",
  "the {a} wind {v} your name,",
  "and I am small, but {t} is not.",
  "somewhere a {n} is dreaming of {t},",
  "{a} and patient, it {v} on,",
  "I found {t} folded in a {n},",
  "the night {v} with {a} {t},",
}

local function fill(tpl, topic)
  local safe = topic:gsub("%%", "%%%%")
  local s = tpl:gsub("{T}", capFirst(safe)):gsub("{t}", safe)
  -- "a {a}" and "a {n}": "an" before a vowel ("an ancient", "an echo")
  s = s:gsub("%f[%a]a {([an])}", function(k)
    local w = pick(k == "a" and ADJ or NOUN)
    return (w:find("^[aeiou]") and "an " or "a ") .. w
  end)
  s = s:gsub("{a}", function() return pick(ADJ) end)
  s = s:gsub("{n}", function() return pick(NOUN) end)
  s = s:gsub("{v}", function() return pick(VERB) end)
  return s
end

local function makePoem(topic)
  local idx, used, lines = {}, {}, {}
  while #idx < 4 do
    local i = math.random(#POEM_LINES)
    if not used[i] then used[i] = true idx[#idx + 1] = i end
  end
  for k, i in ipairs(idx) do
    local line = capFirst(fill(POEM_LINES[i], topic))
    if k == 4 then line = line:gsub("[,%.]$", "") .. "." end
    lines[#lines + 1] = line
  end
  return "A poem about " .. topic .. ":\n" .. table.concat(lines, "\n")
end

local function makeHaiku(topic)
  local forms = {
    { "{T} in the morning,", "a {a} {n} waits for rain,", "the world holds its breath." },
    { "Over the {a} hills,", "{t} {v} like a {n},", "then the silence stays." },
    { "Small {a} {n},", "you taught me about {t},", "now the night is warm." },
  }
  local f = pick(forms)
  local out = {}
  for i, l in ipairs(f) do out[i] = capFirst(fill(l, topic)) end
  return "A short haiku-style poem about " .. topic .. ":\n" .. table.concat(out, "\n")
end

local function makeStory(topic)
  local hero = pick({ "explorer", "robot", "inventor", "knight", "student", "fox", "astronaut", "baker" })
  local name = pick({ "Mira", "Leo", "Juno", "Kai", "Ada", "Finn", "Zara", "Theo", "Ravi", "Noor" })
  local helper = pick({ "owl", "librarian", "turtle", "old wizard", "engineer", "talking cat" })
  local place = pick({ "desert", "frozen sea", "glass mountains", "city of clocks", "dark forest", "floating islands" })
  local n = pick(NOUN)
  if math.random(2) == 1 then
    return "Once upon a time, a " .. pick(ADJ) .. " " .. hero .. " named " .. name .. " found " .. topic
      .. " hidden inside a " .. n .. ". Not knowing what to do, " .. name .. " asked a wise " .. helper .. " for advice. \""
      .. capFirst(topic) .. " is more powerful than it looks,\" the " .. helper .. " said, \"but only if you share it.\" So "
      .. name .. " carried " .. topic .. " across the " .. place .. ", through storms and long nights, until reaching a town that needed it most. "
      .. "The people cheered, and " .. name .. " learned that the best adventures are the ones you share."
  end
  return name .. " the " .. hero .. " had always been told that " .. topic .. " was just a legend. But one morning, a "
    .. pick(ADJ) .. " " .. n .. " appeared at the window with a map to the " .. place .. ". The journey was hard: the "
    .. helper .. " who guided " .. name .. " got lost twice, and the map kept changing. At the end, " .. name
    .. " finally found " .. topic .. ", and it was not treasure at all. It was a lesson: you find what you are brave enough to look for."
end

---------------------------------------------------------------------
-- chat state
---------------------------------------------------------------------
local history = {}
local input = ""
local typing = nil
local scroll = 0
local userName = nil
local lastWords = nil
local lastEntry, lastRank, shownMore = nil, nil, {}
local moreHints = 0
local quiz, riddle = nil, nil
local quizRight, quizTotal = 0, 0

local HELP = "Things to try:\n"
  .. "- solve x^2-5x+6=0\n- derivative of x^3*sin(x)\n- integral of x^2 from 0 to 3\n"
  .. "- limit of sin(x)/x as x approaches 0\n- factor x^2-9, expand (x+2)^3\n"
  .. "- 15% of 80, convert 5 km to miles, 98.6 f to c\n- is 97 prime, gcd of 84 and 36\n"
  .. "- what is photosynthesis, who won ww2\n- capital of japan, symbol for gold\n"
  .. "- poem about rain, story about a dragon, haiku about snow\n"
  .. "- joke, riddle, fact, quiz, score\n- more (after an answer), clear"

local function add(who, text)
  history[#history + 1] = { who = who, text = text }
  if #history > 40 then table.remove(history, 1) end
end

local function reply(text)
  text = text:gsub("{name}", userName or "there")
  typing = { who = "bot", text = text, shown = 0 }
  history[#history + 1] = typing
  if #history > 40 then table.remove(history, 1) end
  timer.start(0.03)
end

local OPENERS = { "Good question! ", "Sure. ", "Here's the short version: ", "Happy to help. ", "", "", "" }

local function answerEntry(i, rank)
  local e = kb[i]
  lastEntry, lastRank = i, rank
  local text = e.a
  if not e.chat then text = pick(OPENERS) .. text end
  if e.more and moreHints < 3 then
    text = text .. " (Type more for details.)"
    moreHints = moreHints + 1
  end
  reply(text)
end

local function doMore()
  if lastEntry and kb[lastEntry].more and not shownMore[lastEntry] then
    shownMore[lastEntry] = true
    reply(kb[lastEntry].more)
    return
  end
  if lastRank then
    for _, i in ipairs(lastRank) do
      if not shownMore["s" .. i] and i ~= lastEntry then
        shownMore["s" .. i] = true
        reply("Related: " .. kb[i].a)
        return
      end
    end
  end
  reply("That's everything I have on that topic. Ask me something else!")
end

local pronouns = { he = true, she = true, it = true, they = true, them = true, his = true, her = true,
  its = true, their = true, that = true, this = true, those = true, these = true, there = true }

local function retrieve(msg)
  local raw = wordList(msg)
  local weights, count = {}, 0
  for _, w in ipairs(raw) do
    local c = correct(w)
    if idf[c] then
      weights[c] = 1
      count = count + 1
    end
  end
  local hasPronoun = false
  for w in msg:gmatch("%a+") do
    if pronouns[w] then hasPronoun = true end
  end
  if lastWords and (hasPronoun or count <= 1) and not msg:find("^%a+$") then
    for w in pairs(lastWords) do
      if not weights[w] then weights[w] = 0.6 end
    end
  end
  local scores, best, bestI = scoreAll(weights)
  if count > 0 then
    local own = {}
    for w, wt in pairs(weights) do if wt == 1 then own[w] = true end end
    lastWords = own
  end
  if best < 3 then return nil end
  -- rank the other strong matches for "more"
  local rank = {}
  for i, s in ipairs(scores) do
    if s >= best * 0.45 and i ~= bestI then rank[#rank + 1] = i end
  end
  table.sort(rank, function(x, y) return scores[x] > scores[y] end)
  -- pick randomly among near-ties for variety
  local ties = { bestI }
  for _, i in ipairs(rank) do
    if scores[i] >= best * 0.97 then ties[#ties + 1] = i end
  end
  return ties[math.random(#ties)], rank
end

local FALLBACKS = {
  "I'm not sure about that one. I'm a small offline model with limited notes. Try rephrasing with key words, or type help to see what I know.",
  "That's outside what I know, sorry. I'm best at math, science, history, geography, English, coding and calculator help.",
  "I don't have an answer for that. If it's math, try writing it like: solve 2x+3=7 or derivative of x^2.",
}

local function lookupElement(s)
  local num = s:match("element%s+(%d+)") or s:match("atomic number%s+(%d+)$")
  if num then
    for _, el in ipairs(elements) do
      if el[1] == tonumber(num) then
        return "Element " .. num .. " is " .. capFirst(el[3]) .. " (" .. el[2] .. ")."
      end
    end
    return "Element " .. num .. " isn't in my short table, but the periodic table has 118 elements."
  end
  local name = s:match("symbol for%s+(%a+)") or s:match("symbol of%s+(%a+)") or s:match("atomic number of%s+(%a+)")
  if name then
    if name == "aluminium" then name = "aluminum" elseif name == "sulphur" then name = "sulfur" end
    for _, el in ipairs(elements) do
      if el[3] == name then
        return capFirst(el[3]) .. " has the symbol " .. el[2] .. " and atomic number " .. el[1] .. "."
      end
    end
  end
  local sym = s:match("what element is%s+(%a%a?)$") or s:match("^what is%s+(%a%a?)%s+on the periodic table")
  if sym then
    for _, el in ipairs(elements) do
      if el[2]:lower() == sym then
        return el[2] .. " is " .. capFirst(el[3]) .. ", atomic number " .. el[1] .. "."
      end
    end
  end
  return nil
end

local function lookupCapital(s)
  local c = s:match("capital of%s+(.+)$") or s:match("^(.+)'s capital$") or s:match("^(.+)%s+capital$")
  if not c then return nil end
  c = c:gsub("^what is%s+", ""):gsub("^what'?s%s+", ""):gsub("^the%s+", ""):gsub("[%?%.!]+$", "")
  c = trim(c)
  local cap = capitals[c]
  if cap then return "The capital of " .. capFirst(c) .. " is " .. cap .. "." end
  return "I don't have the capital of " .. c .. " in my notes."
end

local function topicFrom(s, kind)
  local t = s:match(kind .. "%s+about%s+(.+)$") or s:match(kind .. "%s+on%s+(.+)$") or s:match(kind .. "%s+of%s+(.+)$")
  if t then
    t = trim(t:gsub("[%?%.!]+$", ""))
    if t ~= "" then return t end
  end
  return pick({ "the ocean", "the stars", "autumn", "a lost robot", "the moon", "friendship", "a rainy day" })
end

local function submit()
  local msg = trim(input:lower())
  input = ""
  scroll = 0
  if msg == "" then return end
  add("you", msg)

  -- pending quiz or riddle answers
  if quiz then
    local q = quiz
    quiz = nil
    quizTotal = quizTotal + 1
    for _, a in ipairs(q.a) do
      if msg:find(a, 1, true) then
        quizRight = quizRight + 1
        reply("Correct! Score: " .. quizRight .. "/" .. quizTotal .. ". Type quiz for another.")
        return
      end
    end
    reply("Not quite. The answer is " .. (q.show or q.a[1]) .. ". Score: " .. quizRight .. "/" .. quizTotal .. ".")
    return
  end
  if riddle then
    local r = riddle
    riddle = nil
    for _, k in ipairs(r.k) do
      if msg:find(k, 1, true) then
        reply("Yes! " .. r.a .. " Nice thinking. Type riddle for another.")
        return
      end
    end
    reply("Good guess, but the answer is: " .. r.a)
    return
  end

  -- commands
  if msg == "clear" then history = {} typing = nil return end
  if msg == "help" or msg == "?" or msg == "commands" then reply(HELP) return end
  if msg == "version" then reply("Nova version " .. NOVA_VERSION .. ".") return end
  if msg == "quiz" or msg:find("quiz me") then
    quiz = pick(quizItems)
    reply("Quiz time: " .. quiz.q)
    return
  end
  if msg == "score" then reply("Quiz score: " .. quizRight .. "/" .. quizTotal .. ".") return end
  if msg:find("riddle") then
    riddle = pick(riddles)
    reply("Riddle: " .. riddle.q .. " (type your guess)")
    return
  end
  if msg:find("joke") or msg:find("make me laugh") then reply(pick(jokes)) return end
  if msg == "fact" or msg:find("fun fact") or msg:find("random fact") then reply(pick(funFacts)) return end
  if msg == "more" or msg == "tell me more" or msg == "go on" or msg == "continue" or msg == "elaborate"
      or msg == "explain more" or msg == "details" or msg == "more details" then
    doMore()
    return
  end

  -- remembering the user's name
  local nm = msg:match("^my name is%s+(%a+)") or msg:match("^call me%s+(%a+)") or msg:match("^i am called%s+(%a+)")
  if nm then
    userName = capFirst(nm)
    reply("Nice to meet you, " .. userName .. "! I'll remember that while this app is open.")
    return
  end
  if msg:find("what is my name") or msg:find("whats my name") or msg:find("what's my name") or msg == "who am i" then
    if userName then reply("Your name is " .. userName .. ".") else reply("You haven't told me yet. Say: my name is ...") end
    return
  end

  -- creative writing
  if msg:find("haiku") then reply(makeHaiku(topicFrom(msg, "haiku"))) return end
  if msg:find("poem") then reply(makePoem(topicFrom(msg, "poem"))) return end
  if msg:find("%f[%a]story%f[%A]") then reply(makeStory(topicFrom(msg, "story"))) return end

  -- lookups and math
  local ans = lookupCapital(msg) or lookupElement(msg)
  if ans then reply(ans) return end
  ans = mathTool(msg)
  if ans then
    lastEntry, lastRank = nil, nil
    reply(ans)
    return
  end

  -- knowledge base
  local i, rank = retrieve(msg)
  if i then answerEntry(i, rank) return end
  reply(pick(FALLBACKS))
end

---------------------------------------------------------------------
-- events
---------------------------------------------------------------------
function on.construction()
  math.randomseed(timer.getMilliSecCounter())
  add("bot", "Hi! I'm Nova, a small offline assistant. Ask me a question, give me math to solve, or type help.")
end

function on.timer()
  if typing then
    local t = typing.text
    local n = math.min(#t, typing.shown + 5)
    while n < #t and isCont(t:byte(n + 1)) do n = n + 1 end
    typing.shown = n
    if n >= #t then
      typing.shown = nil
      typing = nil
    end
  end
  if not typing then timer.stop() end
  platform.window:invalidate()
end

function on.charIn(ch)
  if typing then return end
  if #input < 160 then input = input .. ch end
  platform.window:invalidate()
end

function on.backspaceKey()
  input = input:gsub("[%z\1-\127\194-\244][\128-\191]*$", "")
  platform.window:invalidate()
end

function on.enterKey()
  if typing then
    typing.shown = nil
    typing = nil
    timer.stop()
  else
    submit()
  end
  platform.window:invalidate()
end

function on.escapeKey()
  if not typing then
    history = {}
    input = ""
    scroll = 0
    quiz, riddle = nil, nil
  end
  platform.window:invalidate()
end

function on.arrowUp() scroll = scroll + 2 platform.window:invalidate() end
function on.arrowDown() scroll = math.max(0, scroll - 2) platform.window:invalidate() end

---------------------------------------------------------------------
-- drawing
---------------------------------------------------------------------
local function boundary(s, i)
  while i > 1 and isCont(s:byte(i + 1)) do i = i - 1 end
  return i
end

local function wrapText(gc, text, maxW)
  local out = {}
  for para in (text .. "\n"):gmatch("(.-)\n") do
    local line = ""
    for word in para:gmatch("%S+") do
      local try = (line == "") and word or (line .. " " .. word)
      if gc:getStringWidth(try) <= maxW then
        line = try
      else
        if line ~= "" then out[#out + 1] = line end
        while #word > 1 and gc:getStringWidth(word) > maxW do
          local cut = boundary(word, #word - 1)
          while cut > 1 and gc:getStringWidth(word:sub(1, cut)) > maxW do cut = boundary(word, cut - 1) end
          out[#out + 1] = word:sub(1, cut)
          word = word:sub(cut + 1)
        end
        line = word
      end
    end
    out[#out + 1] = line
  end
  return out
end

local LABEL = { you = "you> ", bot = "nova> " }

local function linesFor(gc, m, W)
  local shown = m.shown
  local key = W .. ":" .. tostring(shown)
  if m.key ~= key then
    local body = shown and m.text:sub(1, shown) .. "_" or m.text
    m.lines = wrapText(gc, LABEL[m.who] .. body, W - 8)
    m.key = key
  end
  return m.lines
end

function on.paint(gc)
  local W = platform.window:width()
  local H = platform.window:height()

  -- title bar
  gc:setColorRGB(36, 32, 72)
  gc:fillRect(0, 0, W, 18)
  gc:setColorRGB(255, 255, 255)
  gc:setFont("sansserif", "b", 10)
  gc:drawString("Nova", 6, 2, "top")
  gc:setFont("sansserif", "r", 7)
  local tag = quiz and "quiz" or (riddle and "riddle" or "offline AI")
  gc:drawString(tag, W - gc:getStringWidth(tag) - 6, 4, "top")

  gc:setFont("sansserif", "r", 9)
  local all = {}
  for _, m in ipairs(history) do
    for _, l in ipairs(linesFor(gc, m, W)) do all[#all + 1] = { who = m.who, s = l } end
    all[#all + 1] = { who = m.who, s = "" }
  end

  local top, lh, inputH = 21, 13, 20
  local maxLines = math.floor((H - top - inputH - 2) / lh)
  scroll = math.min(scroll, math.max(0, #all - maxLines))
  local last = #all - scroll
  local first = math.max(1, last - maxLines + 1)
  local y = top
  for i = first, last do
    local l = all[i]
    if l.who == "you" then gc:setColorRGB(30, 90, 200) else gc:setColorRGB(20, 20, 20) end
    if l.s ~= "" then gc:drawString(l.s, 4, y, "top") end
    y = y + lh
  end

  gc:setColorRGB(236, 234, 246)
  gc:fillRect(0, H - inputH, W, inputH)
  gc:setColorRGB(36, 32, 72)
  gc:drawLine(0, H - inputH, W, H - inputH)
  gc:setColorRGB(0, 0, 0)
  local shown
  if typing then
    shown = "nova is typing... (enter to skip)"
  else
    shown = "> " .. input .. "|"
    while gc:getStringWidth(shown) > W - 8 and #shown > 3 do
      local cut = 4
      while isCont(shown:byte(cut)) do cut = cut + 1 end
      shown = "> " .. shown:sub(cut)
    end
  end
  gc:drawString(shown, 4, H - inputH + 3, "top")
end
