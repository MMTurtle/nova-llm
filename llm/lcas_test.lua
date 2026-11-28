-- Tests for Nova's built-in math engine (lcas.lua). Run with lcas_test.ps1.
-- Inputs are written the way Nova's math tool sends them to the CAS (after prepExpr).
local R, P, I = "\226\136\154", "\207\128", "\226\136\158"
local cases = {
  -- plain expressions
  { "2+3*4", "14" }, { "1/3+1/6", "1/2" }, { "2^10", "1024" }, { "10/4", "5/2" }, { "5!", "120" },
  { R .. "(16)", "4" }, { R .. "(8)", "2*" .. R .. "(2)" }, { "sin(" .. P .. "/6)", "1/2" }, { "cos(" .. P .. ")", "-1" },
  { "3.5*2", "7" }, { "approx(1/3)", "0.333333" }, { "approx(" .. R .. "(2))", "1.41421" }, { "mod(17,5)", "2" },
  { "x+x", "2*x" }, { "approx(" .. P .. ")", "3.14159" }, { "ln(1)", "0" }, { "exp(1)", "e" }, { "approx(exp(1))", "2.71828" },
  -- derivatives
  { "derivative(x^2,x)", "2*x" }, { "derivative(x^3*sin(x),x)", "x^3*cos(x)+3*x^2*sin(x)" },
  { "derivative(3*x^4-2*x+7,x)", "12*x^3-2" }, { "derivative(exp(2*x),x)", "2*e^(2*x)" },
  { "derivative(ln(x),x)", "1/x" }, { "derivative(1/x,x)", "-1/x^2" }, { "derivative(" .. R .. "(x),x)", "1/(2*" .. R .. "(x))" },
  { "derivative(sin(x^2),x)", "2*x*cos(x^2)" }, { "derivative(tan(x),x)", "1/cos(x)^2" },
  { "derivative(2^x,x)", "2^x*ln(2)" }, { "derivative((x^2+1)^3,x)", "6*x^5+12*x^3+6*x" },
  -- integrals
  { "integral(x^2,x)", "x^3/3" }, { "integral(x^2,x,0,3)", "9" }, { "integral(sin(x),x,0," .. P .. ")", "2" },
  { "integral(1/x,x)", "ln(|x|)" }, { "integral(1/x,x,1,2)", "ln(2)" }, { "approx(integral(1/x,x,1,2))", "0.693147" },
  { "integral(exp(x),x)", "e^x" }, { "integral(x*exp(x),x)", "x*e^x-e^x" }, { "integral(cos(3*x),x)", "sin(3*x)/3" },
  { "integral(3*x^2+2*x,x)", "x^3+x^2" }, { "integral(exp(-x),x,0," .. I .. ")", "1" },
  { "integral(" .. R .. "(1-x^2),x,-1,1)", "1.5708" },
  -- limits
  { "limit(sin(x)/x,x,0)", "1" }, { "limit((x^2-1)/(x-1),x,1)", "2" }, { "limit(1/x,x," .. I .. ")", "0" },
  { "limit((1-cos(x))/x^2,x,0)", "1/2" }, { "limit(x^2,x,3)", "9" }, { "limit(1/x,x,0)", "undef" },
  { "limit(x*ln(x),x,0)", "0" },
  -- equations
  { "solve(x^2-5*x+6=0,x)", "x=2 or x=3" }, { "solve(2*x+3=7,x)", "x=2" }, { "solve(x^2=2,x)", "x=-" .. R .. "(2) or x=" .. R .. "(2)" },
  { "solve(x^2+x-1=0,x)", "x=(-1-" .. R .. "(5))/2 or x=(-1+" .. R .. "(5))/2" }, { "approx(solve(x^2=2,x))", "x=-1.41421 or x=1.41421" },
  { "solve(x^2+1=0,x)", "false" }, { "solve(x^3-6*x^2+11*x-6=0,x)", "x=1 or x=2 or x=3" }, { "solve(x=x,x)", "true" },
  { "solve(exp(x)=10,x)", "x=2.30259" }, { "solve(x^3+x-1=0,x)", "x=0.682328" }, { "solve(1/x=4,x)", "x=1/4" },
  { "solve(2*x^2-8=0,x)", "x=-2 or x=2" },
  -- algebra
  { "factor(x^2-5*x+6)", "(x-2)*(x-3)" }, { "factor(2*x^2-2)", "2*(x-1)*(x+1)" }, { "factor(x^3-x)", "x*(x-1)*(x+1)" },
  { "factor(x^2+1)", "x^2+1" }, { "factor(360)", "2^3*3^2*5" }, { "factor(x^2-2*x+1)", "(x-1)^2" },
  { "expand((x+1)^2)", "x^2+2*x+1" }, { "expand((x+2)*(x-3))", "x^2-x-6" }, { "expand((a+b)^2)", "a^2+2*a*b+b^2" },
  { "isprime(97)", "true" }, { "isprime(91)", "false" }, { "gcd(12,18)", "6" }, { "lcm(4,6)", "12" },
}
local pass, fail = 0, 0
for _, c in ipairs(cases) do
  local t0 = os.clock()
  local got = LCAS(c[1])
  local ms = (os.clock() - t0) * 1000
  if got == c[2] then pass = pass + 1
  else
    fail = fail + 1
    print(string.format("FAIL %-40s got %-30s want %s", c[1], tostring(got), c[2]))
  end
  if ms > 200 then print(string.format("  slow: %s took %.0f ms", c[1], ms)) end
end
print(string.format("lcas: %d passed, %d failed", pass, fail))
