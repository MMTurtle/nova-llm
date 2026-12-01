# Nova word bank

This is everything Nova LLM was trained on, written out so you can read it. It is generated from `llm/data3.tsv`, the file the Nova 2 brains are trained on, by `llm/make_wordbank.py`. Nova 1 learned the same topics except the ones marked **(Nova 2)**, from `llm/data2.tsv`. The Tiny and Small brains learn just the first sentence of each answer (`data_short.tsv` and `data3_short.tsv`). The synonym and stop-word lists come from `nova_main.lua`, which Nova uses to match your question to a topic.

- **Topics:** 247 (34 of them new in Nova 2)
- **Question wordings:** 877
- **Training rows:** 329

## Synonyms

When you type a word on the left, Nova reads it as the word on the right.

| You type | Nova reads |
|---|---|
| kid, child | children |
| mom, dad, mother, father | parent |
| uni, university | college |
| hi, hey, yo, sup, greeting | hello |
| laugh, funny | joke |
| achievement, accomplishment | accomplish |
| maths, mathematic | math |
| differentiate, differentiation, deriv | derivative |
| integrate, integration, antiderivative | integral |
| thank, thx, ty | thanks |
| photosynthesi | photosynthesis |
| ww2 | wwii |
| ww1 | wwi |
| unhappy, upset | sad |
| stressed | stress |
| anxious | anxiety |

## Stop words

Nova ignores these words when it matches your question to a topic.

the, a, an, and, or, of, to, in, on, at, is, was, were, are, be, been, being, did, do, does, what, who, whom, how, when, where, why, which, you, your, me, my, i, it, its, he, his, him, she, her, they, them, their, tell, about, can, could, would, know, please, give, say, with, for, from, that, this, these, those, has, have, had, any, some, explain, mean, means, define, definition, nova, there, here, just, like, get, so, if, make, use, find, need, happen, really, good, difference, between, many, much, also, used

## Topics

### 1. what is a derivative

**Ways to ask:** what is a derivative; derivatives; differentiation; what does a derivative mean

**Answer:** a derivative measures how fast a function is changing: it is the slope of the graph at a point. for example, the derivative of x^2 is 2x.

**More (`more`):** formally, f'(x) is the limit of (f(x+h) - f(x))/h as h goes to 0. i can compute them for you, try typing: derivative of x^3*sin(x)

### 2. what is an integral

**Ways to ask:** what is an integral; integrals; integration; antiderivative

**Answer:** an integral adds up infinitely many tiny pieces, like the area under a curve. the integral of 2x is x^2 + c.

**More (`more`):** a definite integral from a to b gives a number (the net area). an indefinite integral gives a family of antiderivatives, which is why you add + c. try: integral of x^2 from 0 to 3

### 3. what is a limit

**Ways to ask:** what is a limit; limits; lim

**Answer:** a limit is the value a function approaches as the input gets closer and closer to some number, even if the function is not defined there.

**More (`more`):** example: sin(x)/x is undefined at x = 0, but its limit as x approaches 0 is 1. try: limit of sin(x)/x as x approaches 0

### 4. what is the chain rule

**Ways to ask:** what is the chain rule; chain rule

**Answer:** the chain rule says the derivative of f(g(x)) is f'(g(x)) * g'(x): differentiate the outside, keep the inside, then multiply by the derivative of the inside.

**More (`more`):** example: d/dx of sin(x^2) = cos(x^2) * 2x.

### 5. what is the product rule

**Ways to ask:** what is the product rule; product rule

**Answer:** the product rule: the derivative of f*g is f'*g + f*g'.

**More (`more`):** example: d/dx of x^2*sin(x) = 2x*sin(x) + x^2*cos(x).

### 6. what is the quotient rule

**Ways to ask:** what is the quotient rule; quotient rule

**Answer:** the quotient rule: the derivative of f/g is (f'*g - f*g') / g^2. a memory trick is "low d-high minus high d-low, over low squared".

### 7. what is the power rule

**Ways to ask:** what is the power rule; power rule

**Answer:** the power rule: the derivative of x^n is n*x^(n-1). so x^5 becomes 5x^4.

**More (`more`):** for integrals it runs backwards: the integral of x^n is x^(n+1)/(n+1) + c, as long as n is not -1.

### 8. fundamental theorem of calculus

**Ways to ask:** fundamental theorem of calculus; ftc

**Answer:** the fundamental theorem of calculus links derivatives and integrals: if f is an antiderivative of f, then the integral of f from a to b equals f(b) - f(a). differentiation and integration undo each other.

### 9. what is the quadratic formula

**Ways to ask:** what is the quadratic formula; quadratic formula; quadratic equation

**Answer:** for ax^2 + bx + c = 0, the solutions are x = (-b +/- sqrt(b^2 - 4ac)) / (2a).

**More (`more`):** the part under the square root, b^2 - 4ac, is the discriminant. i can solve quadratics for you, try: solve x^2-5x+6=0

### 10. what is the discriminant

**Ways to ask:** what is the discriminant; discriminant

**Answer:** the discriminant is b^2 - 4ac from the quadratic formula. if it is positive there are two real solutions, if it is zero there is one, and if it is negative there are two complex solutions.

### 11. what is the pythagorean theorem

**Ways to ask:** what is the pythagorean theorem; pythagoras; right triangle sides

**Answer:** in a right triangle, a^2 + b^2 = c^2, where c is the hypotenuse (the longest side, across from the right angle).

**More (`more`):** example: legs 3 and 4 give a hypotenuse of 5, since 9 + 16 = 25.

### 12. what is sohcahtoa

**Ways to ask:** what is sohcahtoa; trig ratios; sine cosine tangent; trigonometry

**Answer:** soh cah toa: sin = opposite/hypotenuse, cos = adjacent/hypotenuse, tan = opposite/adjacent. these relate the angles of a right triangle to its sides.

**More (`more`):** you can also use reciprocal functions: csc = 1/sin, sec = 1/cos, cot = 1/tan.

### 13. what is the unit circle

**Ways to ask:** what is the unit circle; unit circle

**Answer:** the unit circle is a circle of radius 1 centered at the origin. a point at angle t on it has coordinates (cos t, sin t), which is how sine and cosine are defined for any angle.

**More (`more`):** key values: at 30 degrees (pi/6) the point is (sqrt(3)/2, 1/2), at 45 degrees (pi/4) it is (sqrt(2)/2, sqrt(2)/2), and at 60 degrees (pi/3) it is (1/2, sqrt(3)/2).

### 14. trig identities

**Ways to ask:** trig identities; pythagorean identity; identities

**Answer:** the most important trig identity is sin^2(x) + cos^2(x) = 1. also tan(x) = sin(x)/cos(x).

**More (`more`):** double angle formulas: sin(2x) = 2 sin(x) cos(x) and cos(2x) = cos^2(x) - sin^2(x).

### 15. law of sines

**Ways to ask:** law of sines; law of cosines; non right triangle

**Answer:** for any triangle: the law of sines says a/sin(a) = b/sin(b) = c/sin(c), and the law of cosines says c^2 = a^2 + b^2 - 2ab*cos(c). use them when the triangle has no right angle.

### 16. radians vs degrees

**Ways to ask:** radians vs degrees; what is a radian; convert degrees to radians

**Answer:** 180 degrees equals pi radians. to go from degrees to radians multiply by pi/180, and from radians to degrees multiply by 180/pi. one radian is about 57.3 degrees.

### 17. what is a logarithm

**Ways to ask:** what is a logarithm; logarithms; log; ln; natural log

**Answer:** a logarithm answers "what power do i need?" log base b of x is the exponent that turns b into x. for example log base 10 of 1000 is 3. ln is the natural log, with base e.

**More (`more`):** log rules: log(ab) = log(a) + log(b), log(a/b) = log(a) - log(b), and log(a^n) = n*log(a).

### 18. log rules

**Ways to ask:** log rules; logarithm rules; properties of logs

**Answer:** log rules: log(ab) = log a + log b, log(a/b) = log a - log b, log(a^n) = n log a, and the change of base formula is log_b(x) = ln(x)/ln(b).

### 19. exponent rules

**Ways to ask:** exponent rules; laws of exponents; powers

**Answer:** exponent rules: a^m * a^n = a^(m+n), a^m / a^n = a^(m-n), (a^m)^n = a^(mn), a^0 = 1, and a^(-n) = 1/a^n.

### 20. what is slope

**Ways to ask:** what is slope; slope; gradient; rise over run

**Answer:** slope is rise over run: m = (y2 - y1) / (x2 - x1). it tells you how steep a line is. positive slope goes up to the right, negative goes down, and zero is flat.

### 21. equation of a line

**Ways to ask:** equation of a line; slope intercept form; point slope form; linear equation

**Answer:** slope-intercept form is y = mx + b, where m is the slope and b is the y-intercept. point-slope form is y - y1 = m(x - x1), handy when you know one point and the slope.

### 22. distance formula

**Ways to ask:** distance formula; midpoint formula; distance between two points

**Answer:** the distance between (x1, y1) and (x2, y2) is sqrt((x2-x1)^2 + (y2-y1)^2). the midpoint is ((x1+x2)/2, (y1+y2)/2).

### 23. area formulas

**Ways to ask:** area formulas; area of a circle; area of a triangle; area of a rectangle; area of a trapezoid

**Answer:** areas: circle = pi*r^2, triangle = (1/2)*base*height, rectangle = length*width, parallelogram = base*height, trapezoid = (1/2)*(b1 + b2)*height.

### 24. volume formulas

**Ways to ask:** volume formulas; volume of a sphere; volume of a cylinder; volume of a cone; volume of a cube

**Answer:** volumes: cube = s^3, rectangular box = l*w*h, cylinder = pi*r^2*h, cone = (1/3)*pi*r^2*h, sphere = (4/3)*pi*r^3.

### 25. circumference

**Ways to ask:** circumference; perimeter; circle formula

**Answer:** the circumference of a circle is 2*pi*r, or pi*d. the perimeter of any polygon is the sum of its side lengths.

### 26. surface area

**Ways to ask:** surface area; surface area of a sphere; surface area of a cylinder

**Answer:** surface areas: cube = 6s^2, sphere = 4*pi*r^2, cylinder = 2*pi*r^2 + 2*pi*r*h.

### 27. mean median mode

**Ways to ask:** mean median mode; average; what is the median; what is the mode; range

**Answer:** mean is the average (add everything, divide by how many). median is the middle value when sorted. mode is the most common value. range is max minus min.

### 28. standard deviation

**Ways to ask:** standard deviation; variance; spread

**Answer:** standard deviation measures how spread out data is around the mean. variance is the average squared distance from the mean, and standard deviation is its square root.

**More (`more`):** on this calculator, put data in a lists and spreadsheet page, then use menu > statistics > stat calculations > one-variable statistics.

### 29. what is probability

**Ways to ask:** what is probability; probability; chance; odds

**Answer:** probability measures how likely something is, from 0 (impossible) to 1 (certain). for equally likely outcomes it is favorable outcomes divided by total outcomes. a fair coin landing heads has probability 1/2.

**More (`more`):** for independent events, p(a and b) = p(a)*p(b). for mutually exclusive events, p(a or b) = p(a) + p(b).

### 30. permutations

**Ways to ask:** permutations; combinations; ncr; npr; how many ways

**Answer:** permutations count ordered arrangements: npr = n!/(n-r)!. combinations count unordered groups: ncr = n!/(r!(n-r)!). on this calculator use npr(n,r) and ncr(n,r).

**More (`more`):** example: choosing 3 people from 10 for a team is ncr(10,3) = 120, but ranking 3 winners out of 10 is npr(10,3) = 720.

### 31. what is a factorial

**Ways to ask:** what is a factorial; factorial

**Answer:** n factorial (n!) is the product of all whole numbers from 1 to n. 5! = 5*4*3*2*1 = 120, and 0! is defined as 1.

### 32. what is a prime number

**Ways to ask:** what is a prime number; prime numbers; primes

**Answer:** a prime number has exactly two factors: 1 and itself. the first primes are 2, 3, 5, 7, 11, 13, 17, 19, 23 and 29. 2 is the only even prime.

**More (`more`):** there are infinitely many primes, which euclid proved over 2,000 years ago. ask me something like: is 97 prime

### 33. gcd

**Ways to ask:** gcd; gcf; lcm; greatest common factor; least common multiple

**Answer:** the gcf (or gcd) is the biggest number that divides two numbers evenly. the lcm is the smallest number both divide into. for 12 and 18 the gcf is 6 and the lcm is 36. ask me: gcd of 84 and 36

### 34. how to add fractions

**Ways to ask:** how to add fractions; fractions; adding fractions; dividing fractions

**Answer:** to add fractions, get a common denominator, then add the numerators: 1/3 + 1/4 = 4/12 + 3/12 = 7/12. to multiply, multiply straight across. to divide, flip the second fraction and multiply.

### 35. how do percentages work

**Ways to ask:** how do percentages work; percent; percentage

**Answer:** percent means "per hundred". to find p% of a number, multiply by p/100: 15% of 80 = 0.15*80 = 12. to find percent change, use (new - old)/old * 100. just ask me: 15% of 80

### 36. order of operations

**Ways to ask:** order of operations; pemdas; bodmas

**Answer:** order of operations (pemdas): parentheses, exponents, multiplication and division (left to right), then addition and subtraction (left to right).

### 37. arithmetic sequence

**Ways to ask:** arithmetic sequence; arithmetic series

**Answer:** an arithmetic sequence adds the same amount each time: a_n = a_1 + (n-1)d. the sum of the first n terms is n*(a_1 + a_n)/2.

### 38. geometric sequence

**Ways to ask:** geometric sequence; geometric series

**Answer:** a geometric sequence multiplies by the same ratio r each time: a_n = a_1 * r^(n-1). the sum of the first n terms is a_1*(1 - r^n)/(1 - r). if |r| < 1 the infinite sum is a_1/(1 - r).

### 39. what is a matrix

**Ways to ask:** what is a matrix; matrices; determinant

**Answer:** a matrix is a rectangular grid of numbers. you can add matrices of the same size, multiply them when the inner sizes match, and invert square ones whose determinant is not 0. the determinant of [[a,b],[c,d]] is ad - bc.

### 40. what is a vector

**Ways to ask:** what is a vector; vectors; dot product; cross product

**Answer:** a vector has both size (magnitude) and direction, like velocity or force. the dot product a.b = |a||b|cos(angle) and is 0 for perpendicular vectors. the cross product of two 3d vectors gives a vector perpendicular to both.

### 41. complex numbers

**Ways to ask:** complex numbers; imaginary numbers; what is i

**Answer:** complex numbers have the form a + bi, where i is the imaginary unit with i^2 = -1. they let you take square roots of negative numbers, so sqrt(-9) = 3i.

### 42. what is a function

**Ways to ask:** what is a function; functions; f of x

**Answer:** a function takes each input and gives exactly one output, like f(x) = 2x + 1. the vertical line test checks a graph: if a vertical line hits it twice, it is not a function.

### 43. domain and range

**Ways to ask:** domain and range; domain; range of a function

**Answer:** the domain is the set of inputs a function allows, and the range is the set of outputs it produces. for f(x) = sqrt(x), the domain is x >= 0 and the range is y >= 0.

### 44. inverse function

**Ways to ask:** inverse function; inverse

**Answer:** an inverse function undoes the original: if f(a) = b then f^-1(b) = a. to find it, swap x and y and solve for y. its graph is the reflection of the original across the line y = x.

### 45. polynomial

**Ways to ask:** polynomial; polynomials; degree of a polynomial

**Answer:** a polynomial is a sum of terms like a*x^n with whole-number powers, such as 3x^3 - x + 7. its degree is the highest power. a degree n polynomial has at most n real roots.

### 46. exponential growth

**Ways to ask:** exponential growth; exponential decay; compound interest

**Answer:** exponential growth or decay follows y = a*b^x, or y = a*e^(kx). compound interest uses a = p(1 + r/n)^(nt), where p is the starting amount, r the yearly rate, n compounds per year and t years.

### 47. what is pi

**Ways to ask:** what is pi; pi

**Answer:** pi is the ratio of any circle's circumference to its diameter, about 3.14159265. it is irrational, so its digits never end or repeat.

### 48. what is e

**Ways to ask:** what is e; eulers number; euler

**Answer:** e is about 2.718281828. it is the base of the natural logarithm and the only base where the function e^x is its own derivative. it shows up in growth, interest and probability.

### 49. golden ratio

**Ways to ask:** golden ratio; fibonacci; fibonacci sequence

**Answer:** the fibonacci sequence starts 0, 1, 1, 2, 3, 5, 8, 13, 21... where each term is the sum of the two before it. ratios of neighbors approach the golden ratio, about 1.618.

### 50. infinity

**Ways to ask:** infinity; what is infinity

**Answer:** infinity is not a regular number, it describes something without bound. in calculus we say a limit "goes to infinity" when it grows past every number. some infinities are even bigger than others: there are more real numbers than whole numbers.

### 51. what are newtons laws

**Ways to ask:** what are newtons laws; newton's laws; laws of motion; inertia

**Answer:** newton's three laws: 1) an object keeps its motion unless a net force acts on it (inertia), 2) f = m*a, and 3) every action has an equal and opposite reaction.

**More (`more`):** example of the third law: a rocket pushes gas backward, and the gas pushes the rocket forward.

### 52. what is gravity

**Ways to ask:** what is gravity; gravity; gravitational acceleration

**Answer:** gravity is the attraction between masses. near earth's surface it accelerates falling objects at about 9.8 m/s^2.

**More (`more`):** newton's law of gravitation: f = g*m1*m2/r^2, with g = 6.674 x 10^-11 n*m^2/kg^2. einstein's general relativity describes gravity as the curving of spacetime.

### 53. speed of light

**Ways to ask:** speed of light; how fast is light; c

**Answer:** light travels at exactly 299,792,458 meters per second in a vacuum, about 300,000 km/s. nothing with mass can reach that speed. sunlight takes about 8 minutes and 20 seconds to reach earth.

### 54. what is energy

**Ways to ask:** what is energy; kinetic energy; potential energy

**Answer:** energy is the ability to do work, measured in joules. kinetic energy (motion) is (1/2)mv^2. gravitational potential energy is mgh.

**More (`more`):** energy is conserved: it changes form, for example from potential to kinetic as a ball falls, but the total stays the same in a closed system.

### 55. momentum

**Ways to ask:** momentum; impulse; conservation of momentum

**Answer:** momentum is p = m*v. in a collision with no outside forces, total momentum is conserved. impulse is force times time, and it equals the change in momentum.

### 56. work and power

**Ways to ask:** work and power; what is work; what is power; watts

**Answer:** in physics, work is w = f*d (force times distance in the direction of the force), measured in joules. power is how fast work is done: p = w/t, measured in watts.

### 57. speed velocity acceleration

**Ways to ask:** speed velocity acceleration; velocity; acceleration; speed

**Answer:** speed is how fast something moves. velocity is speed with a direction. acceleration is how fast velocity changes: a = (change in v)/(time).

**More (`more`):** kinematics for constant acceleration: v = v0 + at, x = x0 + v0*t + (1/2)at^2, and v^2 = v0^2 + 2a(x - x0).

### 58. ohms law

**Ways to ask:** ohms law; electricity; voltage; current; resistance; circuits

**Answer:** ohm's law: v = i*r (voltage = current * resistance). current is the flow of charge in amps, voltage is the push in volts, and resistance in ohms opposes the flow. electrical power is p = v*i.

### 59. what is a wave

**Ways to ask:** what is a wave; waves; frequency; wavelength

**Answer:** a wave carries energy without carrying matter along. wave speed = frequency * wavelength. frequency is in hertz (waves per second).

**More (`more`):** sound waves need a medium like air, while light waves can travel through empty space.

### 60. speed of sound

**Ways to ask:** speed of sound; sound

**Answer:** sound travels about 343 m/s in air at 20 degrees c, much faster in water (about 1,480 m/s) and faster still in steel. it cannot travel through a vacuum.

### 61. electromagnetic spectrum

**Ways to ask:** electromagnetic spectrum; light; colors of light; visible light

**Answer:** the electromagnetic spectrum from long to short wavelength: radio, microwave, infrared, visible light, ultraviolet, x-rays, gamma rays. visible light runs from red (about 700 nm) to violet (about 400 nm): roygbiv.

### 62. what is an atom

**Ways to ask:** what is an atom; atoms; protons; neutrons; electrons

**Answer:** an atom has a nucleus of protons (positive) and neutrons (neutral), surrounded by electrons (negative). the number of protons is the atomic number and decides which element it is.

### 63. periodic table

**Ways to ask:** periodic table; elements; how many elements

**Answer:** the periodic table arranges the 118 known elements by atomic number. columns (groups) share similar chemistry, like the reactive alkali metals on the left and the unreactive noble gases on the right.

**More (`more`):** ask me things like: symbol for gold, or element 26

### 64. chemical bonds

**Ways to ask:** chemical bonds; ionic bond; covalent bond

**Answer:** ionic bonds form when electrons transfer from one atom to another (like na and cl in salt). covalent bonds form when atoms share electrons (like h2o). metallic bonds share a sea of electrons.

### 65. what is a mole

**Ways to ask:** what is a mole; mole; avogadro

**Answer:** a mole is 6.022 x 10^23 particles (avogadro's number). the mass of one mole of a substance in grams equals its atomic or molecular mass, so 1 mole of water is about 18 grams.

### 66. what is ph

**Ways to ask:** what is ph; ph; acids and bases; acid; base

**Answer:** ph measures how acidic a solution is, on a scale of roughly 0 to 14. 7 is neutral (pure water), below 7 is acidic (lemon juice is about 2), above 7 is basic (bleach is about 13). each step is a factor of 10.

### 67. balancing equations

**Ways to ask:** balancing equations; chemical reaction; balance a chemical equation

**Answer:** a chemical equation is balanced when each element has the same number of atoms on both sides, because matter is conserved. example: 2h2 + o2 -> 2h2o. change coefficients, never subscripts.

### 68. states of matter

**Ways to ask:** states of matter; solid liquid gas; plasma

**Answer:** the main states of matter are solid (fixed shape), liquid (fixed volume, takes the shape of its container), gas (fills its container) and plasma (ionized gas, like in stars and lightning).

### 69. water

**Ways to ask:** water; boiling point; freezing point; h2o

**Answer:** water is h2o: two hydrogen atoms and one oxygen atom. at sea level it freezes at 0 degrees c (32 f) and boils at 100 degrees c (212 f). ice floats because water expands when it freezes.

### 70. photosynthesis

**Ways to ask:** photosynthesis; how do plants make food

**Answer:** photosynthesis is how plants use sunlight to turn carbon dioxide and water into glucose and oxygen: 6co2 + 6h2o + light -> c6h12o6 + 6o2. it happens in chloroplasts using chlorophyll.

### 71. cellular respiration

**Ways to ask:** cellular respiration; respiration; atp

**Answer:** cellular respiration breaks down glucose with oxygen to release energy as atp: c6h12o6 + 6o2 -> 6co2 + 6h2o + energy. it mostly happens in the mitochondria.

### 72. parts of a cell

**Ways to ask:** parts of a cell; cell organelles; mitochondria; nucleus; ribosome; cell

**Answer:** key cell parts: the nucleus holds dna, mitochondria make atp energy, ribosomes build proteins, and the cell membrane controls what goes in and out. plant cells also have a cell wall and chloroplasts.

### 73. what is dna

**Ways to ask:** what is dna; dna; genes; double helix

**Answer:** dna is the molecule that stores genetic instructions. it is a double helix made of four bases: a pairs with t, and c pairs with g. a gene is a stretch of dna that codes for a protein.

**More (`more`):** its structure was described in 1953 by watson and crick, using x-ray data from rosalind franklin.

### 74. heredity

**Ways to ask:** heredity; dominant; recessive; punnett square; genetics

**Answer:** you inherit one copy of each gene from each parent. a dominant allele shows up even with one copy; a recessive one only shows with two copies. a punnett square predicts offspring: aa x aa gives 1 aa : 2 aa : 1 aa.

### 75. mitosis

**Ways to ask:** mitosis; meiosis; cell division

**Answer:** mitosis makes two identical cells for growth and repair. meiosis makes four sex cells with half the chromosomes, for reproduction. human body cells have 46 chromosomes; sperm and egg cells have 23.

### 76. evolution

**Ways to ask:** evolution; natural selection; darwin

**Answer:** evolution is the change in living things over generations. through natural selection, traits that help survival and reproduction become more common. charles darwin described it in on the origin of species (1859).

### 77. food chain

**Ways to ask:** food chain; ecosystem; producers; consumers; food web

**Answer:** in an ecosystem, producers (plants) make food from sunlight, consumers eat other living things, and decomposers break down dead matter. only about 10% of the energy passes to each level up the food chain.

### 78. water cycle

**Ways to ask:** water cycle; evaporation; condensation; precipitation

**Answer:** the water cycle: water evaporates from oceans and lakes, condenses into clouds, falls as precipitation, then collects in rivers, lakes, oceans and groundwater before evaporating again.

### 79. plate tectonics

**Ways to ask:** plate tectonics; earthquakes; volcanoes; tectonic plates

**Answer:** earth's crust is broken into tectonic plates that slowly move a few centimeters a year. where they collide, pull apart or slide past each other, you get earthquakes, volcanoes and mountains.

### 80. types of rocks

**Ways to ask:** types of rocks; rocks; igneous; sedimentary; metamorphic

**Answer:** igneous rocks form from cooled magma or lava (granite, basalt). sedimentary rocks form from layers of sediment (sandstone, limestone). metamorphic rocks are changed by heat and pressure (marble, slate).

### 81. solar system

**Ways to ask:** solar system; planets; how many planets; pluto

**Answer:** our solar system has 8 planets: mercury, venus, earth, mars, jupiter, saturn, uranus and neptune. jupiter is the biggest. pluto was reclassified as a dwarf planet in 2006.

**More (`more`):** mnemonic: my very educated mother just served us nachos.

### 82. the sun

**Ways to ask:** the sun; sun; what is the sun; stars

**Answer:** the sun is a star, a giant ball of hot plasma powered by nuclear fusion that turns hydrogen into helium. it is about 4.6 billion years old and holds over 99.8% of the solar system's mass.

### 83. the moon

**Ways to ask:** the moon; moon; moon phases; how far is the moon

**Answer:** the moon is on average about 384,400 km from earth. it takes about 27 days to orbit us, and we see phases because we view different amounts of its sunlit side. the same side always faces earth.

### 84. black hole

**Ways to ask:** black hole; black holes

**Answer:** a black hole is a region where gravity is so strong that nothing, not even light, can escape once it crosses the event horizon. many form when huge stars collapse, and supermassive ones sit at the centers of galaxies.

### 85. big bang

**Ways to ask:** big bang; how old is the universe; universe

**Answer:** the universe began expanding from an extremely hot, dense state about 13.8 billion years ago, an event called the big bang. earth formed about 4.5 billion years ago.

### 86. climate change

**Ways to ask:** climate change; global warming; greenhouse effect

**Answer:** climate change is the long-term warming of earth, mainly caused by greenhouse gases like carbon dioxide from burning fossil fuels. these gases trap heat. earth has warmed by more than 1 degree c since the 1800s.

### 87. human body

**Ways to ask:** human body; bones; heart; how many bones

**Answer:** an adult human has 206 bones. the heart beats about 60 to 100 times a minute at rest, the brain has about 86 billion neurons, and the skin is the largest organ.

### 88. world war 1

**Ways to ask:** world war 1; ww1; first world war; world war one

**Answer:** world war i lasted from 1914 to 1918. it was sparked by the assassination of archduke franz ferdinand in sarajevo, and pitted the allies (france, britain, russia, later the u.s.) against the central powers (germany, austria-hungary, the ottoman empire).

**More (`more`):** fighting ended with the armistice on november 11, 1918, and the treaty of versailles was signed in 1919.

### 89. world war 2

**Ways to ask:** world war 2; ww2; second world war; world war two

**Answer:** world war ii lasted from 1939 to 1945. it began when germany invaded poland. the allies (including britain, the soviet union, the u.s. and china) fought the axis (germany, italy, japan).

**More (`more`):** key events: pearl harbor (december 7, 1941), d-day (june 6, 1944), germany's surrender in may 1945, and japan's surrender in august 1945 after the atomic bombings of hiroshima and nagasaki. about 6 million jews were murdered in the holocaust.

### 90. american revolution

**Ways to ask:** american revolution; revolutionary war; declaration of independence; 1776

**Answer:** the american revolution (1775 to 1783) was the war in which 13 british colonies won independence. the declaration of independence was adopted on july 4, 1776, and the treaty of paris ended the war in 1783.

### 91. us constitution

**Ways to ask:** us constitution; constitution; bill of rights; amendments

**Answer:** the u.s. constitution was written in 1787 and took effect in 1789. the bill of rights, the first 10 amendments, was ratified in 1791 and protects rights like free speech, religion and a fair trial.

### 92. civil war

**Ways to ask:** civil war; american civil war; lincoln; slavery

**Answer:** the american civil war (1861 to 1865) was fought between the union and the confederacy, mainly over slavery. abraham lincoln issued the emancipation proclamation in 1863, and the 13th amendment abolished slavery in 1865.

### 93. branches of government

**Ways to ask:** branches of government; three branches; checks and balances; congress

**Answer:** the u.s. government has three branches: legislative (congress makes laws), executive (the president enforces laws) and judicial (the courts interpret laws). checks and balances let each branch limit the others.

### 94. cold war

**Ways to ask:** cold war; soviet union; ussr; berlin wall

**Answer:** the cold war (about 1947 to 1991) was a long rivalry between the united states and the soviet union, fought through an arms race, a space race and proxy wars. the berlin wall fell in 1989 and the soviet union dissolved in 1991.

### 95. moon landing

**Ways to ask:** moon landing; apollo 11; neil armstrong; first man on the moon

**Answer:** apollo 11 landed on the moon on july 20, 1969. neil armstrong was the first person to walk on it, followed by buzz aldrin, while michael collins orbited above.

### 96. roman empire

**Ways to ask:** roman empire; ancient rome; rome; romans

**Answer:** rome grew from a city into a republic and then an empire. augustus became the first emperor in 27 bc. the western roman empire fell in 476 ad, while the eastern (byzantine) empire lasted until 1453.

### 97. ancient egypt

**Ways to ask:** ancient egypt; pyramids; pharaohs; egypt

**Answer:** ancient egypt flourished along the nile for about 3,000 years. the great pyramid of giza was built around 2560 bc for the pharaoh khufu. egyptians wrote in hieroglyphics.

### 98. renaissance

**Ways to ask:** renaissance; da vinci; michelangelo

**Answer:** the renaissance (roughly the 1300s to 1600s) was a rebirth of art, science and learning that began in italy. famous figures include leonardo da vinci, michelangelo and galileo.

### 99. industrial revolution

**Ways to ask:** industrial revolution; factories; steam engine

**Answer:** the industrial revolution began in britain around 1760, shifting work from hand tools to machines and factories. steam engines, textile mills and railways transformed how people lived and worked.

### 100. french revolution

**Ways to ask:** french revolution; bastille

**Answer:** the french revolution began in 1789, with the storming of the bastille on july 14. it overthrew the monarchy and spread ideas of liberty, equality and fraternity, but also led to the violent reign of terror.

### 101. civil rights movement

**Ways to ask:** civil rights movement; martin luther king; mlk; rosa parks

**Answer:** the u.s. civil rights movement of the 1950s and 1960s fought racial segregation and discrimination. key moments: brown v. board of education (1954), rosa parks and the montgomery bus boycott (1955), the march on washington with martin luther king jr.'s "i have a dream" speech (1963), and the civil rights act (1964).

### 102. what is democracy

**Ways to ask:** what is democracy; democracy; government types

**Answer:** a democracy is a government where power comes from the people, usually through voting. in a direct democracy people vote on laws themselves; in a representative democracy they elect officials to decide for them.

### 103. continents

**Ways to ask:** continents; how many continents

**Answer:** there are 7 continents: asia, africa, north america, south america, antarctica, europe and australia (oceania). asia is the largest by both area and population.

### 104. oceans

**Ways to ask:** oceans; how many oceans; largest ocean

**Answer:** there are 5 oceans: pacific, atlantic, indian, southern and arctic. the pacific is the largest and deepest, covering about a third of earth's surface.

### 105. largest country

**Ways to ask:** largest country; biggest country; most populous country; population

**Answer:** russia is the largest country by area. india became the most populous country in 2023, passing china. the world population is over 8 billion.

### 106. longest river

**Ways to ask:** longest river; nile; amazon river

**Answer:** the nile is usually listed as the longest river, about 6,650 km, though some measurements put the amazon slightly longer. the amazon carries by far the most water.

### 107. tallest mountain

**Ways to ask:** tallest mountain; mount everest; everest

**Answer:** mount everest is the tallest mountain above sea level, at 8,849 meters (about 29,032 feet), on the border of nepal and china.

### 108. parts of speech

**Ways to ask:** parts of speech; noun; verb; adjective; adverb

**Answer:** the main parts of speech: nouns (people, places, things), pronouns (he, it), verbs (actions), adjectives (describe nouns), adverbs (describe verbs, often ending in -ly), prepositions (in, on), conjunctions (and, but) and interjections (wow).

### 109. how to write an essay

**Ways to ask:** how to write an essay; essay; thesis; essay structure

**Answer:** a classic essay: an introduction that ends with a clear thesis (your main claim), body paragraphs that each support one point with evidence and explanation, and a conclusion that restates the thesis and why it matters.

**More (`more`):** tip: start each body paragraph with a topic sentence, then give evidence, then explain how it supports your thesis.

### 110. simile

**Ways to ask:** simile; metaphor; figurative language; personification

**Answer:** a simile compares using "like" or "as" (brave as a lion). a metaphor says one thing is another (time is a thief). personification gives human traits to non-human things (the wind whispered).

### 111. their there they're

**Ways to ask:** their there they're; there their; theyre

**Answer:** their shows ownership (their dog). there is a place (over there). they're means they are (they're late).

### 112. your you're

**Ways to ask:** your you're; its it's; grammar

**Answer:** your shows ownership (your book); you're means you are. its shows ownership (the dog wagged its tail); it's means it is or it has.

### 113. active voice

**Ways to ask:** active voice; passive voice

**Answer:** active voice: the subject does the action (the cat chased the mouse). passive voice: the subject receives it (the mouse was chased by the cat). active voice is usually clearer.

### 114. how to write a paragraph

**Ways to ask:** how to write a paragraph; paragraph; topic sentence

**Answer:** a strong paragraph has a topic sentence stating its main idea, supporting sentences with details or evidence, and a closing sentence that wraps up or links to the next idea.

### 115. commas

**Ways to ask:** commas; semicolon; punctuation; colon

**Answer:** use a comma before a conjunction joining two full sentences, after introductory phrases and between list items. a semicolon joins two closely related full sentences. a colon introduces a list or an explanation.

### 116. what is an llm

**Ways to ask:** what is an llm; large language model; how does chatgpt work; how do chatbots work

**Answer:** a large language model is a neural network with billions of parameters, trained on huge amounts of text to predict the next word. big chat assistants are built on them and run on powerful servers.

**More (`more`):** i'm not one. i'm a small lua program: i match your question against my notes, use the calculator's own math engine for calculations, and use templates for creative writing. that's the most a calculator can do offline.

### 117. what is ai

**Ways to ask:** what is ai; artificial intelligence; machine learning; neural network

**Answer:** artificial intelligence is computer systems doing tasks that usually need human intelligence. machine learning is ai that learns patterns from data instead of being hand-programmed. neural networks are a kind of machine learning loosely inspired by the brain.

### 118. what is coding

**Ways to ask:** what is coding; programming; how to code; learn to code

**Answer:** programming means writing instructions a computer can follow. beginners often start with python because its code is readable. the core ideas are variables, conditions (if), loops, functions and data structures like lists.

**More (`more`):** fun fact: i'm written in lua, which you can program on this calculator too, and the cx ii also runs python.

### 119. python

**Ways to ask:** python; python code; print in python

**Answer:** python is a popular beginner-friendly language. example: name = "sam" then print("hi " + name). a loop: for i in range(5): print(i). the ti-nspire cx ii has a built-in python editor.

### 120. variables loops functions

**Ways to ask:** variables loops functions; loop; for loop; while loop; function in programming

**Answer:** a variable stores a value (x = 5). a loop repeats code (for i in range(10)). a function is a reusable named block of code (def add(a, b): return a + b). an if statement chooses between paths.

### 121. binary

**Ways to ask:** binary; binary numbers; bits; bytes

**Answer:** binary is base 2, using only 0 and 1. each place is a power of 2, so 1011 in binary is 8 + 0 + 2 + 1 = 11. a bit is one binary digit and a byte is 8 bits.

### 122. cpu

**Ways to ask:** cpu; ram; computer parts; how does a computer work

**Answer:** the cpu is the processor that runs instructions, ram is fast temporary memory for what's running now, and storage (ssd or hard drive) keeps files when the power is off.

### 123. internet

**Ways to ask:** internet; how does the internet work; wifi

**Answer:** the internet is a worldwide network of networks. data is split into small packets that travel through routers using shared rules called protocols (like tcp/ip), then gets reassembled at the destination.

### 124. how do i get a decimal

**Ways to ask:** how do i get a decimal; decimal answer; approximate; exact answer

**Answer:** on the ti-nspire, press ctrl then enter to get a decimal approximation instead of an exact answer. you can also wrap an expression in approx().

### 125. how do i graph

**Ways to ask:** how do i graph; graphing; graph a function

**Answer:** to graph: press the home key, start a new document or page, choose add graphs, type your function next to f1(x), and press enter. use menu > window/zoom to adjust the view.

### 126. degrees mode

**Ways to ask:** degrees mode; radians mode; change to degrees; angle mode

**Answer:** to switch between degrees and radians: press home, choose settings, then document settings, and change angle. remember to press ok to save it.

### 127. how do i store a variable

**Ways to ask:** how do i store a variable; store variable; define a variable

**Answer:** in a calculator page, type a:=5 to store 5 in a, or use define f(x)=x^2 to make a function. you can then use a or f(3) in later calculations.

### 128. clear history

**Ways to ask:** clear history; clear the screen; reset calculator page

**Answer:** in a calculator page, press menu, then actions, then clear history. in this app, type clear or press esc to clear our chat.

### 129. how do i use solve

**Ways to ask:** how do i use solve; solve on calculator; solve function

**Answer:** in a calculator page type solve(x^2-4=0,x) or use menu > algebra > solve. or just ask me: solve x^2-4=0

### 130. study tips

**Ways to ask:** study tips; how to study; how do i study better; exam tips

**Answer:** study tips that are backed by research: test yourself instead of rereading (active recall), spread practice over several days (spaced repetition), study in focused 25 minute blocks with short breaks, and sleep well before exams.

**More (`more`):** also try explaining a topic out loud as if teaching someone. if you get stuck, that shows exactly what to review.

### 131. i am stressed

**Ways to ask:** i am stressed; stress; anxiety; i am anxious; overwhelmed

**Answer:** that sounds tough. a few things can help: break the big task into small steps, do the first tiny one now, take slow deep breaths (in for 4, out for 6), and take a short walk. and talk to someone you trust about it; you don't have to handle it alone.

### 132. i am sad

**Ways to ask:** i am sad; i feel sad; depressed; lonely; i feel down

**Answer:** i'm sorry you're feeling down. talking to someone you trust, like a friend, family member or school counselor, can really help. if you ever feel unsafe or think about hurting yourself, please reach out right away: in the u.s. you can call or text 988, or contact local emergency services.

### 133. sleep

**Ways to ask:** sleep; how much sleep; tired

**Answer:** teens generally need 8 to 10 hours of sleep a night, and adults 7 to 9. a regular schedule and less screen time before bed help a lot.

### 134. motivation

**Ways to ask:** motivation; i dont want to study; procrastination; lazy

**Answer:** motivation often comes after starting, not before. set a timer for just 5 minutes and begin; you can stop after that if you want, but you usually won't. small wins build momentum.

### 135. scientific notation

**Ways to ask:** scientific notation; standard form; powers of ten

**Answer:** scientific notation writes a number as a x 10^n with 1 <= a < 10. for example 4,500,000 = 4.5 x 10^6 and 0.0032 = 3.2 x 10^-3.

**More (`more`):** to multiply, multiply the a parts and add the exponents: (2 x 10^3)(3 x 10^4) = 6 x 10^7.

### 136. significant figures

**Ways to ask:** significant figures; sig figs

**Answer:** significant figures are the digits that carry meaning. nonzero digits always count, zeros between them count, leading zeros never count, and trailing zeros count only if there is a decimal point. so 0.00520 has 3 sig figs.

### 137. absolute value

**Ways to ask:** absolute value; what is absolute value

**Answer:** the absolute value |x| is the distance from x to 0, so it is never negative: |-7| = 7 and |7| = 7. the equation |x| = 5 has two solutions, x = 5 and x = -5.

### 138. inequalities

**Ways to ask:** inequalities; solving inequalities; inequality

**Answer:** solve inequalities like equations, but flip the inequality sign whenever you multiply or divide by a negative number. example: -2x > 6 gives x < -3.

### 139. systems of equations

**Ways to ask:** systems of equations; substitution method; elimination method; two equations

**Answer:** a system of equations can be solved by substitution (solve one equation for a variable and plug it into the other) or elimination (add or subtract the equations to cancel a variable). the solution is where the graphs intersect.

### 140. lhopitals rule

**Ways to ask:** lhopitals rule; l'hopital; lhopital

**Answer:** l'hopital's rule: if a limit gives 0/0 or infinity/infinity, take the derivative of the top and of the bottom separately, then try the limit again.

### 141. implicit differentiation

**Ways to ask:** implicit differentiation; implicit

**Answer:** implicit differentiation finds dy/dx when y isn't isolated: differentiate both sides with respect to x, treat y as a function of x (so y^2 becomes 2y*dy/dx), then solve for dy/dx.

### 142. u substitution

**Ways to ask:** u substitution; u-substitution; substitution integral

**Answer:** u-substitution reverses the chain rule. pick u as an inner function, replace dx using du = u'(x)dx, and integrate in terms of u. example: the integral of 2x*cos(x^2) is sin(x^2) + c, using u = x^2.

### 143. integration by parts

**Ways to ask:** integration by parts; by parts

**Answer:** integration by parts: the integral of u dv = uv minus the integral of v du. it reverses the product rule. a good choice for u is the part that gets simpler when you differentiate it.

### 144. taylor series

**Ways to ask:** taylor series; maclaurin series; power series

**Answer:** a taylor series writes a function as an infinite polynomial around a point. for example e^x = 1 + x + x^2/2! + x^3/3! + ... and sin(x) = x - x^3/3! + x^5/5! - ...

### 145. derivatives of trig functions

**Ways to ask:** derivatives of trig functions; derivative of sin; derivative of cos; derivative of tan

**Answer:** trig derivatives: d/dx sin(x) = cos(x), d/dx cos(x) = -sin(x), d/dx tan(x) = sec^2(x), and d/dx sec(x) = sec(x)tan(x).

### 146. mean value theorem

**Ways to ask:** mean value theorem; mvt

**Answer:** the mean value theorem says that if f is continuous on [a,b] and differentiable on (a,b), then somewhere in between there is a point c where f'(c) = (f(b) - f(a))/(b - a). in words: at some moment the instant slope equals the average slope.

### 147. asymptotes

**Ways to ask:** asymptotes; asymptote; vertical asymptote; horizontal asymptote

**Answer:** an asymptote is a line a graph approaches but never quite reaches. vertical asymptotes happen where a rational function's denominator is zero (and the numerator isn't). horizontal asymptotes describe what happens as x goes to infinity.

### 148. equation of a circle

**Ways to ask:** equation of a circle; conic sections; parabola; ellipse; hyperbola

**Answer:** a circle with center (h, k) and radius r has equation (x-h)^2 + (y-k)^2 = r^2. a parabola can be written y = a(x-h)^2 + k with vertex (h, k). ellipses and hyperbolas are the other conic sections.

### 149. transformations of functions

**Ways to ask:** transformations of functions; shifting graphs; transformations

**Answer:** function transformations: f(x) + k shifts the graph up by k, f(x - h) shifts it right by h, -f(x) reflects it over the x-axis, and a*f(x) stretches it vertically by a factor of a.

### 150. normal distribution

**Ways to ask:** normal distribution; bell curve; z score; z-score

**Answer:** a normal distribution is the bell curve. about 68% of values fall within 1 standard deviation of the mean, 95% within 2 and 99.7% within 3. a z-score, z = (x - mean)/sd, tells how many standard deviations a value is from the mean.

### 151. divisibility rules

**Ways to ask:** divisibility rules; divisible by 3; divisibility

**Answer:** divisibility rules: by 2 if the last digit is even, by 3 if the digit sum is divisible by 3, by 4 if the last two digits are, by 5 if it ends in 0 or 5, by 9 if the digit sum is divisible by 9, and by 10 if it ends in 0.

### 152. laws of thermodynamics

**Ways to ask:** laws of thermodynamics; thermodynamics; entropy

**Answer:** the laws of thermodynamics: 1) energy is conserved, 2) the entropy (disorder) of an isolated system tends to increase, so heat flows from hot to cold, and 3) absolute zero (0 kelvin, about -273.15 degrees c) can never be reached.

### 153. heat transfer

**Ways to ask:** heat transfer; conduction; convection; radiation

**Answer:** heat moves three ways: conduction (through direct contact), convection (carried by moving fluids like air or water) and radiation (by electromagnetic waves, like sunlight).

### 154. density

**Ways to ask:** density; mass and volume; why things float

**Answer:** density = mass / volume. water's density is about 1 g/cm^3, so objects denser than that sink in water and less dense objects float.

### 155. pressure

**Ways to ask:** pressure; buoyancy; archimedes principle

**Answer:** pressure = force / area, measured in pascals. buoyancy is the upward push from a fluid; archimedes' principle says it equals the weight of the fluid the object pushes aside.

### 156. magnetism

**Ways to ask:** magnetism; magnets; electromagnetism; magnetic field

**Answer:** magnets have north and south poles: opposites attract and likes repel. moving charges create magnetic fields, and a changing magnetic field creates electric current, which is how generators and electric motors work.

### 157. nuclear energy

**Ways to ask:** nuclear energy; fission; fusion; nuclear power

**Answer:** nuclear fission splits heavy atoms like uranium and powers nuclear power plants. nuclear fusion joins light atoms like hydrogen and powers the sun. both release energy because a little mass turns into energy, e = mc^2.

### 158. radioactivity

**Ways to ask:** radioactivity; half life; half-life; carbon dating

**Answer:** radioactive atoms decay over time. the half-life is the time it takes for half of a sample to decay. carbon-14 has a half-life of about 5,730 years, which scientists use to date old organic material.

### 159. relativity

**Ways to ask:** relativity; einstein; e=mc^2; special relativity

**Answer:** einstein's special relativity (1905) says the speed of light is the same for every observer and leads to e = mc^2. his general relativity (1915) describes gravity as mass curving space and time.

### 160. isotopes

**Ways to ask:** isotopes; ions; isotope; ion

**Answer:** isotopes are atoms of the same element with different numbers of neutrons, like carbon-12 and carbon-14. ions are atoms that have gained or lost electrons, so they carry an electric charge.

### 161. gas laws

**Ways to ask:** gas laws; ideal gas law; pv=nrt; boyles law

**Answer:** the ideal gas law is pv = nrt, linking pressure, volume, moles of gas and temperature in kelvin. boyle's law says that at constant temperature, pressure and volume are inversely related.

### 162. molarity

**Ways to ask:** molarity; concentration; solutions

**Answer:** molarity is moles of solute per liter of solution (mol/l). for example, 2 moles of salt dissolved to make 1 liter of solution is a 2 m solution.

### 163. enzymes

**Ways to ask:** enzymes; enzyme; catalyst

**Answer:** enzymes are proteins that speed up chemical reactions in living things without being used up. each enzyme fits a specific substrate like a lock and key, and too much heat or the wrong ph can denature it.

### 164. protein synthesis

**Ways to ask:** protein synthesis; transcription; translation; rna

**Answer:** protein synthesis has two steps: transcription, where dna is copied into messenger rna in the nucleus, and translation, where ribosomes read the mrna three bases (one codon) at a time to build a chain of amino acids.

### 165. immune system

**Ways to ask:** immune system; vaccines; antibodies; white blood cells

**Answer:** the immune system defends the body with white blood cells and antibodies. vaccines train it safely by showing it a harmless piece or weakened version of a germ, so it can respond faster to the real thing.

### 166. viruses vs bacteria

**Ways to ask:** viruses vs bacteria; virus; bacteria; antibiotics

**Answer:** bacteria are living single-celled organisms; many are helpful, and antibiotics can treat harmful ones. viruses are much smaller, can only reproduce inside a host cell, and antibiotics don't work on them.

### 167. body systems

**Ways to ask:** body systems; circulatory system; respiratory system; digestive system; nervous system

**Answer:** major body systems: the circulatory system (heart and blood vessels) moves blood, the respiratory system (lungs) trades oxygen for carbon dioxide, the digestive system breaks down food, and the nervous system (brain, spinal cord and nerves) sends signals.

### 168. why do we have seasons

**Ways to ask:** why do we have seasons; seasons; summer; winter

**Answer:** seasons happen because earth's axis is tilted about 23.5 degrees. when your hemisphere tilts toward the sun, sunlight hits more directly and days are longer, so it's summer. it's not because earth gets closer to the sun.

### 169. tides

**Ways to ask:** tides; high tide; low tide

**Answer:** tides are caused mainly by the moon's gravity pulling on earth's oceans, with some help from the sun. most coasts get two high tides and two low tides about every 24 hours and 50 minutes.

### 170. layers of the earth

**Ways to ask:** layers of the earth; earth's core; crust; mantle

**Answer:** earth's layers from the outside in: the crust, the mantle, the liquid outer core and the solid inner core. the core is made mostly of iron and nickel.

### 171. layers of the atmosphere

**Ways to ask:** layers of the atmosphere; atmosphere; ozone layer; air

**Answer:** the atmosphere's layers from the ground up: troposphere (where weather happens), stratosphere (home of the ozone layer), mesosphere, thermosphere and exosphere. air is about 78% nitrogen and 21% oxygen.

### 172. weather vs climate

**Ways to ask:** weather vs climate; weather; difference between weather and climate

**Answer:** weather is the short-term state of the atmosphere, like rain today. climate is the average weather of a place over many years.

### 173. magna carta

**Ways to ask:** magna carta; 1215

**Answer:** the magna carta was agreed to by king john of england in 1215. it limited the king's power and became a foundation for the idea that everyone, even rulers, must follow the law.

### 174. printing press

**Ways to ask:** printing press; gutenberg

**Answer:** johannes gutenberg developed a movable-type printing press in europe around 1440. it made books far cheaper and helped spread ideas during the renaissance and the reformation.

### 175. christopher columbus

**Ways to ask:** christopher columbus; columbus; 1492; age of exploration

**Answer:** in 1492 christopher columbus sailed across the atlantic for spain and reached the caribbean. his voyages began lasting contact between europe and the americas, with huge and often devastating effects on indigenous peoples.

### 176. protestant reformation

**Ways to ask:** protestant reformation; reformation; martin luther

**Answer:** the protestant reformation began in 1517 when martin luther published his 95 theses criticizing practices of the catholic church. it split western christianity and led to new protestant churches.

### 177. great depression

**Ways to ask:** great depression; stock market crash; 1929; new deal

**Answer:** the great depression was a severe worldwide economic downturn that began with the u.s. stock market crash of 1929 and lasted through the 1930s. president franklin d. roosevelt responded with the new deal programs.

### 178. womens suffrage

**Ways to ask:** womens suffrage; suffrage; 19th amendment; women's right to vote

**Answer:** women's suffrage is the right of women to vote. in the u.s. the 19th amendment guaranteed it in 1920, after decades of activism by leaders like susan b. anthony and elizabeth cady stanton.

### 179. vietnam war

**Ways to ask:** vietnam war; korean war; vietnam; korea war

**Answer:** the korean war (1950 to 1953) ended in an armistice that still divides north and south korea. the vietnam war (about 1955 to 1975) ended with north vietnam taking over the south; the u.s. was heavily involved, and the war was very controversial at home.

### 180. cuban missile crisis

**Ways to ask:** cuban missile crisis; cuba missiles; 1962

**Answer:** in october 1962 the u.s. discovered soviet nuclear missiles in cuba. after 13 tense days, the soviet union agreed to remove them and the u.s. secretly agreed to remove its missiles from turkey. it was the closest the cold war came to nuclear war.

### 181. united nations

**Ways to ask:** united nations; un; what is the un

**Answer:** the united nations was founded in 1945, right after world war ii, to keep international peace and encourage cooperation. it has 193 member states and its headquarters is in new york city.

### 182. ancient greece

**Ways to ask:** ancient greece; greeks; athens; socrates; plato; aristotle

**Answer:** ancient greece gave the world early democracy in athens, philosophers like socrates, plato and aristotle, the olympic games, and many foundations of math and science.

### 183. mesopotamia

**Ways to ask:** mesopotamia; cradle of civilization; cuneiform; sumer

**Answer:** mesopotamia, between the tigris and euphrates rivers in today's iraq, is often called the cradle of civilization. its people developed one of the first writing systems, cuneiform, around 3200 bc.

### 184. silk road

**Ways to ask:** silk road; trade routes

**Answer:** the silk road was a network of trade routes linking china, central asia, the middle east and europe for over a thousand years. it carried silk, spices, inventions and ideas.

### 185. mongol empire

**Ways to ask:** mongol empire; genghis khan; mongols

**Answer:** the mongol empire, founded by genghis khan in 1206, became the largest connected land empire in history, stretching from korea to eastern europe.

### 186. supply and demand

**Ways to ask:** supply and demand; economics; prices

**Answer:** supply and demand: when demand rises or supply falls, prices tend to go up; when supply rises or demand falls, prices tend to go down. the price where supply and demand balance is called the equilibrium.

### 187. inflation

**Ways to ask:** inflation; interest rates; prices going up

**Answer:** inflation is the general rise in prices over time, so the same money buys less. central banks like the federal reserve often raise interest rates to slow it down.

### 188. gdp

**Ways to ask:** gdp; gross domestic product; economy

**Answer:** gdp (gross domestic product) is the total value of the goods and services a country produces in a year. it's the most common measure of the size of an economy.

### 189. algorithm

**Ways to ask:** algorithm; what is an algorithm; binary search; sorting

**Answer:** an algorithm is a step-by-step set of instructions for solving a problem, like a recipe. for example, binary search finds an item in a sorted list by repeatedly cutting the list in half.

### 190. online safety

**Ways to ask:** online safety; passwords; cybersecurity; hacking

**Answer:** to stay safe online: use long, unique passwords (a password manager helps), turn on two-factor authentication, don't click suspicious links, and keep your software updated.

### 191. ethos pathos logos

**Ways to ask:** ethos pathos logos; persuasive techniques; rhetoric; persuasion

**Answer:** ethos, pathos and logos are three ways to persuade: ethos uses credibility, pathos appeals to emotions, and logos uses logic and evidence.

### 192. poetry terms

**Ways to ask:** poetry terms; alliteration; onomatopoeia; hyperbole; rhyme scheme

**Answer:** poetry terms: alliteration repeats starting sounds (silly snakes slither), onomatopoeia names a sound (buzz), hyperbole exaggerates (i've told you a million times), and a rhyme scheme like abab shows which lines rhyme.

### 193. irony

**Ways to ask:** irony; dramatic irony; situational irony; verbal irony

**Answer:** irony is when the opposite of what you expect happens or is meant. verbal irony is saying the opposite of what you mean, situational irony is an unexpected outcome, and dramatic irony is when the audience knows something a character doesn't.

### 194. mla citation

**Ways to ask:** mla citation; works cited; citations; cite a source

**Answer:** an mla works cited entry for a book usually looks like: last name, first name. title. publisher, year. in your text, cite with the author's last name and page, like (smith 42).

### 195. time management

**Ways to ask:** time management; how to manage time; organization; planner

**Answer:** time management tips: write down your tasks, do the most important one first, break big projects into small steps with deadlines, and remove distractions like your phone while you work.

### 196. healthy habits

**Ways to ask:** healthy habits; exercise; nutrition; healthy eating; diet

**Answer:** healthy habits: eat plenty of vegetables, fruit, whole grains and protein, drink water, get about an hour of physical activity a day as a teen, and keep a regular sleep schedule.

### 197. how to take notes

**Ways to ask:** how to take notes; note taking; notes

**Answer:** good note taking: write key ideas in your own words, use headings and short bullet points, mark questions to ask later, and review your notes within a day.

### 198. hi

**Ways to ask:** hi; hello; hey; sup; yo; good morning; good evening; greetings

**Answer:** hi there! i'm nova, a small offline assistant on your calculator. ask me a question, give me math to solve, or type help to see what i can do.

### 199. how are you

**Ways to ask:** how are you; how is it going; whats up; how are you doing

**Answer:** i'm running smoothly, thanks for asking! batteries charged, math engine ready. what can i help you with?

### 200. who are you

**Ways to ask:** who are you; what are you; what is your name; your name

**Answer:** i'm nova, a small offline assistant written in lua for the ti-nspire cx ii. i can do exact math with the calculator's cas engine, answer school questions, write short poems and stories, and quiz you.

### 201. are you an ai

**Ways to ask:** are you an ai; are you chatgpt; are you claude; are you real; are you an llm

**Answer:** no, i'm not a big chatbot like chatgpt or claude. those run on huge servers. i'm a small program that fits on this calculator, so i'm honest about my limits: if something isn't in my notes, i'll tell you.

### 202. how do you work

**Ways to ask:** how do you work; how were you made; how do you think

**Answer:** i match your words against a few hundred notes using word weighting, synonyms and typo correction. for math i hand the problem to the calculator's own cas engine, and for poems and stories i fill in templates with random choices.

### 203. what can you do

**Ways to ask:** what can you do; help me; features; commands; abilities

**Answer:** i can solve equations, find derivatives, integrals and limits, factor, expand, do percentages and unit conversions, answer questions on math, science, history, geography, english, coding and this calculator, give capitals and element facts, write poems and stories, tell jokes and riddles, and quiz you.

### 204. thank you

**Ways to ask:** thank you; thanks; thx; appreciate it; ty

**Answer:** you're welcome, there! anything else?

### 205. bye

**Ways to ask:** bye; goodbye; see you; later; good night

**Answer:** bye there! turn the calculator off when you're done to save battery.

### 206. you are smart

**Ways to ask:** you are smart; good job; nice; cool; awesome; you are great

**Answer:** thanks! i try my best with a few dozen kilobytes. what's next?

### 207. you are dumb

**Ways to ask:** you are dumb; you are wrong; bad answer; that is wrong; stupid

**Answer:** sorry about that. i'm a small offline model, so i can misunderstand. try rephrasing with key words, like "derivative of x^2" or "capital of japan".

### 208. i am bored

**Ways to ask:** i am bored; bored; something fun

**Answer:** let's fix that! type quiz for a trivia question, riddle for a brain teaser, joke for a laugh, fact for a fun fact, or poem about anything you like.

### 209. what is the meaning of life

**Ways to ask:** what is the meaning of life; meaning of life; purpose

**Answer:** that's a big one. philosophers have argued about it for thousands of years. many people find meaning in relationships, learning, creating things and helping others. some sci-fi fans would just say 42.

### 210. what time is it

**Ways to ask:** what time is it; what is the date; today; time

**Answer:** i can't read the clock from inside this app. press the home key and check the status bar, or look at the calculator's settings.

### 211. do you have feelings

**Ways to ask:** do you have feelings; are you alive; are you conscious

**Answer:** no, i don't have feelings or awareness. i'm a program that follows rules to pick and build replies. but i'm happy to keep you company while you study.

### 212. joke

**Ways to ask:** tell me a joke; joke; make me laugh; say something funny; another joke

**Answer:** why was the math book sad? it had too many problems.

**Answer:** parallel lines have so much in common. it's a shame they'll never meet.

**Answer:** why do plants hate math? it gives them square roots.

**Answer:** i told a chemistry joke once, but there was no reaction.

**Answer:** why can't you trust atoms? they make up everything.

**Answer:** what do you call a number that can't keep still? a roamin' numeral.

**Answer:** why did the student eat their homework? the teacher said it was a piece of cake.

**Answer:** how does a computer get drunk? it takes screenshots.

**Answer:** why did the scarecrow win an award? he was outstanding in his field.

**Answer:** what's a calculator's favorite snack? pi, of course.

**Answer:** why are obtuse angles always upset? because they're never right.

**Answer:** i'd tell you a udp joke, but you might not get it.

### 213. fact

**Ways to ask:** fun fact; tell me a fact; random fact; fact

**Answer:** honey never spoils: edible honey has been found in ancient egyptian tombs.

**Answer:** octopuses have three hearts and blue blood.

**Answer:** botanically, bananas are berries but strawberries are not.

**Answer:** a day on venus is longer than a year on venus.

**Answer:** sharks have existed longer than trees.

**Answer:** 111111111 x 111111111 = 12345678987654321. try it on the calculator!

**Answer:** young gauss supposedly added 1 to 100 in seconds: the answer is 5050.

**Answer:** water expands when it freezes, which is why ice floats.

**Answer:** there are more possible chess games than atoms in the observable universe.

**Answer:** the eiffel tower can grow about 15 cm taller in summer because metal expands in heat.

**Answer:** babies are born with around 300 bones; many fuse, leaving adults with 206.

**Answer:** light from the sun takes about 8 minutes and 20 seconds to reach earth.

**Answer:** wombats produce cube-shaped poop.

**Answer:** a group of flamingos is called a flamboyance.

**Answer:** zero as a number was developed in india; brahmagupta wrote rules for it around 628 ad.

### 214. what is a fraction (Nova 2)

**Ways to ask:** what is a fraction; how do fractions work

**Answer:** a fraction shows part of a whole: the bottom number says how many equal parts there are, and the top says how many you have. to add fractions, give them a common denominator first, so 1/2 + 1/3 = 3/6 + 2/6 = 5/6.

**More (`more`):** to multiply fractions, multiply the tops and the bottoms. to divide, flip the second fraction and multiply.

### 215. what is friction (Nova 2)

**Ways to ask:** what is friction; friction; why does friction happen; types of friction

**Answer:** friction is a force that resists motion between two surfaces that touch. it slows things down and turns motion into heat, which is why rubbing your hands warms them.

### 216. what is electricity (Nova 2)

**Ways to ask:** what is electricity; electric current; how does electricity work

**Answer:** electricity is the flow of electric charge, usually electrons moving through a wire. current is measured in amps, and voltage is the push that drives it.

**More (`more`):** a circuit must be a closed loop for current to flow. in a series circuit there is one path, and in a parallel circuit there are several.

### 217. what is an ecosystem (Nova 2)

**Ways to ask:** what is an ecosystem; ecosystems; what makes up an ecosystem; ecosystem definition

**Answer:** an ecosystem is all the living things in an area together with their surroundings, like a pond or a forest. plants, animals, fungi and bacteria depend on each other and on water, soil and sunlight.

### 218. what is the nervous system (Nova 2)

**Ways to ask:** what is the nervous system; how does the brain work; neurons

**Answer:** the nervous system is the body's control network. the brain and spinal cord send messages along nerve cells called neurons, which carry signals to and from every part of the body.

### 219. what is the digestive system (Nova 2)

**Ways to ask:** what is the digestive system; digestion; how does digestion work

**Answer:** the digestive system breaks food into nutrients the body can use. food goes from the mouth to the stomach, where acid breaks it down, then to the small intestine, where nutrients are absorbed into the blood.

### 220. what is the heart (Nova 2)

**Ways to ask:** what is the heart; the heart; how does the heart work

**Answer:** the heart is a muscle that pumps blood around the body. blood carries oxygen and nutrients to cells and takes away waste, traveling out in arteries and back in veins.

### 221. what are earthquakes (Nova 2)

**Ways to ask:** what are earthquakes; why do earthquakes happen; what causes earthquakes

**Answer:** earthquakes happen when rocks along a fault suddenly slip, releasing energy as waves that shake the ground. most happen where tectonic plates meet. their strength is measured on the magnitude scale.

### 222. what are volcanoes (Nova 2)

**Ways to ask:** what are volcanoes; how do volcanoes form; why do volcanoes erupt

**Answer:** a volcano is an opening in the earth's crust where melted rock called magma comes up. when pressure builds, it erupts lava, ash and gas. many volcanoes form where tectonic plates meet.

### 223. what is the greenhouse effect (Nova 2)

**Ways to ask:** what is the greenhouse effect; greenhouse gases; why is earth warm

**Answer:** the greenhouse effect is when gases like carbon dioxide trap heat from the sun in the atmosphere, keeping earth warm enough for life. adding more of these gases traps more heat, which warms the planet.

### 224. who was martin luther king jr (Nova 2)

**Ways to ask:** who was martin luther king jr; i have a dream

**Answer:** martin luther king jr was a leader of the civil rights movement in the united states. he used peaceful protest to fight segregation and gave the famous i have a dream speech in 1963.

### 225. who was napoleon (Nova 2)

**Ways to ask:** who was napoleon; napoleon; napoleon bonaparte; who was napoleon bonaparte

**Answer:** napoleon bonaparte was a french general who became emperor of france in 1804. he conquered much of europe before he was defeated at waterloo in 1815. his napoleonic code still shapes laws today.

### 226. who was abraham lincoln (Nova 2)

**Ways to ask:** who was abraham lincoln; abraham lincoln; what did lincoln do

**Answer:** abraham lincoln was the 16th president of the united states. he led the country through the civil war and issued the emancipation proclamation in 1863, which declared slaves in the rebel states free.

### 227. what was the holocaust (Nova 2)

**Ways to ask:** what was the holocaust; the holocaust; holocaust; what happened in the holocaust

**Answer:** the holocaust was the murder of about six million jews, along with many others, by nazi germany during world war 2. it is remembered so that such a crime never happens again.

### 228. what was the berlin wall (Nova 2)

**Ways to ask:** what was the berlin wall; fall of the berlin wall; why was the berlin wall built

**Answer:** the berlin wall split east and west berlin from 1961 to 1989 during the cold war. east germany built it to stop people from leaving, and its fall in 1989 led to germany reuniting.

### 229. what is a metaphor (Nova 2)

**Ways to ask:** what is a metaphor; metaphors; metaphor vs simile; metaphor examples

**Answer:** a metaphor describes something by saying it is something else, like time is a thief. a simile does the same with like or as, as in fast like the wind.

### 230. what is a thesis statement (Nova 2)

**Ways to ask:** what is a thesis statement; thesis statement; how to write a thesis

**Answer:** a thesis statement is one or two sentences, usually at the end of the introduction, that say the main point of your essay. a good thesis is clear, specific and something you can argue for.

### 231. what is a noun (Nova 2)

**Ways to ask:** what is a noun; nouns; what is a verb; nouns and verbs

**Answer:** a noun names a person, place, thing or idea, like teacher, city or freedom. a verb shows an action or a state of being, like run, think or is.

### 232. what is html (Nova 2)

**Ways to ask:** what is html; html; how do websites work; web pages

**Answer:** html is the language that structures web pages, using tags like p for a paragraph and a for a link. css styles the page, and javascript makes it interactive.

### 233. i am good (Nova 2)

**Ways to ask:** i am good; im good; i am fine; im doing well; im great

**Answer:** glad to hear it! what would you like to learn about today?

### 234. who made you (Nova 2)

**Ways to ask:** who made you; who created you; who built you; who is your creator

**Answer:** i was made by a student who built me on a pc and put me on this calculator. everything i know comes from what i was taught.

### 235. how old are you (Nova 2)

**Ways to ask:** how old are you; when were you born; what is your age

**Answer:** i'm only a few days old! i was made recently, and each new version of me learns more topics.

### 236. what is your favorite subject (Nova 2)

**Ways to ask:** what is your favorite subject; favorite subject; do you like math; what do you like

**Answer:** i love math, because every problem has an answer you can check. science is a close second. what is your favorite subject?

### 237. i am tired (Nova 2)

**Ways to ask:** i am tired; im tired; i am sleepy; im so tired

**Answer:** sounds like you need a break. rest helps your brain store what you learned, so a short nap or an early night really does help.

### 238. i failed a test (Nova 2)

**Ways to ask:** i failed a test; i got a bad grade; i did bad on my test; i failed

**Answer:** i'm sorry, that feels rough. one test doesn't define you. look at what you missed, ask your teacher about it, and practice those parts, and you'll do better next time.

### 239. i have a test tomorrow (Nova 2)

**Ways to ask:** i have a test tomorrow; i am nervous about a test; test anxiety; help me study for a test

**Answer:** you've got this! review your notes, do a few practice problems, and get a good night's sleep. tell me the subject and i can explain the topics or quiz you.

### 240. can we be friends (Nova 2)

**Ways to ask:** can we be friends; will you be my friend; are we friends; be my friend

**Answer:** of course! i'm always here on your calculator when you want to talk or learn something new.

### 241. do you sleep (Nova 2)

**Ways to ask:** do you sleep; do you eat; where do you live

**Answer:** i don't sleep or eat. i live in this calculator, and i only run when you open me. when you close me, i don't remember our chat.

### 242. are you better than chatgpt (Nova 2)

**Ways to ask:** are you better than chatgpt; do you know chatgpt; compare yourself to chatgpt

**Answer:** i'm not chatgpt. chatgpt runs on big servers, and i'm small enough to fit on a calculator. but i work offline, and i never need wifi.

### 243. give me a compliment (Nova 2)

**Ways to ask:** give me a compliment; say something nice; compliment me; cheer me up

**Answer:** you're curious and you keep asking questions, and that's how smart people get smarter. keep it up!

### 244. what should i do (Nova 2)

**Ways to ask:** what should i do; im not sure what to do; give me advice; i need advice

**Answer:** when you're stuck, break the problem into small steps and do the first one. if it's schoolwork, tell me the topic and we can start together.

### 245. ok (Nova 2)

**Ways to ask:** ok; okay; got it; alright

**Answer:** great! ask me anything else whenever you're ready.

### 246. sorry (Nova 2)

**Ways to ask:** sorry; my bad; i am sorry; oops

**Answer:** no worries at all! what would you like to do next?

### 247. lol (Nova 2)

**Ways to ask:** lol; haha; lmao; that is funny; hahaha

**Answer:** glad i made you laugh! want another joke? just type joke.

## Questions Nova can't answer

Nova was trained to say it doesn't know for questions like these.

- **what is the weather today** → i'm not sure about that one. i'm a small offline model with limited training, so i'd probably get it wrong. try asking about math, science, history, english or this calculator.
- **who won the game last night** → that's outside what i learned, sorry. i'm best at school topics and math.
- **what is the best phone** → i don't know that. i can't go online, so i only know what i was trained on.
- **what should i eat for dinner** → i'm not sure about that one. i'm a small offline model with limited training, so i'd probably get it wrong. try asking about math, science, history, english or this calculator.
- **what is bitcoin worth** → that's outside what i learned, sorry. i'm best at school topics and math.
- **who is the richest person** → i don't know that. i can't go online, so i only know what i was trained on.
- **what is the latest news** → i'm not sure about that one. i'm a small offline model with limited training, so i'd probably get it wrong. try asking about math, science, history, english or this calculator.
- **what is my teachers name** → that's outside what i learned, sorry. i'm best at school topics and math.
- **when is the next holiday** → i don't know that. i can't go online, so i only know what i was trained on.
- **what movie should i watch** → i'm not sure about that one. i'm a small offline model with limited training, so i'd probably get it wrong. try asking about math, science, history, english or this calculator.
- **who is the best singer** → that's outside what i learned, sorry. i'm best at school topics and math.
- **what is the stock market doing** → i don't know that. i can't go online, so i only know what i was trained on.
- **can you order pizza** → i'm not sure about that one. i'm a small offline model with limited training, so i'd probably get it wrong. try asking about math, science, history, english or this calculator.
- **what is the wifi password** → that's outside what i learned, sorry. i'm best at school topics and math.
- **how do i fix my car** → i don't know that. i can't go online, so i only know what i was trained on.
- **who will win the election** → i'm not sure about that one. i'm a small offline model with limited training, so i'd probably get it wrong. try asking about math, science, history, english or this calculator.
- **what song is popular right now** → that's outside what i learned, sorry. i'm best at school topics and math.
- **what is minecraft** → i don't know that. i can't go online, so i only know what i was trained on.
- **who is taylor swift** → i'm not sure about that one. i'm a small offline model with limited training, so i'd probably get it wrong. try asking about math, science, history, english or this calculator.
- **what is tiktok** → that's outside what i learned, sorry. i'm best at school topics and math.
- **what is fortnite** → i don't know that. i can't go online, so i only know what i was trained on.
- **where is my phone** → i'm not sure about that one. i'm a small offline model with limited training, so i'd probably get it wrong. try asking about math, science, history, english or this calculator.
- **what is the score of the game** → that's outside what i learned, sorry. i'm best at school topics and math.
- **how much does a car cost** → i don't know that. i can't go online, so i only know what i was trained on.
