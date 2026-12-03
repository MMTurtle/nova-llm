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
