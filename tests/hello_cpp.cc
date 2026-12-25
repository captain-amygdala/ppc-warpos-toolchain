#include <iostream>
#include <vector>
#include <string>
#include <stdexcept>
struct Guard {
    std::string name;
    Guard(const std::string& n) : name(n) {}
    ~Guard() { std::cout << "Guard destroyed: " << name << "\n"; }
};
int main() {
    std::vector<int> v = {10, 20, 30, 42};
    int sum = 0;
    for (int x : v) sum += x;
    std::cout << "Hello from ppc-warpos-g++ (C++17)! sum=" << sum << "\n";
    try {
        Guard g("unwind-test");
        throw std::runtime_error("C++ exception works on WarpOS!");
    } catch (const std::exception& e) {
        std::cout << "Caught: " << e.what() << "\n";
    }
    return 0;
}
