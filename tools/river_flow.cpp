// Offline 2D shallow-water solver for the fixed whitewater course.
// Build and run through bake_rapids.gd. Coordinates are right and downstream,
// in metres, measured along the river. The downhill grade of each row is a body
// force, so elevations are relative to the falling river level.
#include <algorithm>
#include <cmath>
#include <fstream>
#include <iostream>
#include <vector>

using namespace std;
constexpr float g = 9.81f;
constexpr float inlet_speed = 3.5f, discharge = 4.5f; // m/s and m²/s per metre of width

struct Cell {
    float bed, h, u, v;
    bool solid;
};
struct Change { float h, x, y; };

float sq(float a) { return a*a; }
float ramp(float x) { return clamp(x, 0.f, 1.f); }

// Hydrostatic reconstruction at the higher bed on each face. Subtracting
// each side's own hydrostatic pressure preserves a still lake over steps.
// A reflected ghost state at a wall gives zero normal mass flux.
template<bool lateral>
void face(Cell a, Cell b, Change &da, Change &db) {
    if (a.solid && b.solid) return;
    if (!lateral) { swap(a.u, a.v); swap(b.u, b.v); }
    if (a.solid) { a = b; a.u = -b.u; }
    if (b.solid) { b = a; b.u = -a.u; }
    float top = max(a.bed, b.bed);
    float l = max(0.f, a.h + (a.bed - top)), r = max(0.f, b.h + (b.bed - top));
    float cl = sqrt(g*l), cr = sqrt(g*r);
    float sl = min(0.f, min(a.u-cl, b.u-cr)), sr = max(0.f, max(a.u+cl, b.u+cr));
    if (sr == sl) return;
    // HLL flux for depth and both momentum components.
    float fl = sr*l*(a.u-sl)/(sr-sl), fr = -sl*r*(b.u-sr)/(sr-sl);
    float pl = 0.5f*g*l*l, pr = 0.5f*g*r*r;
    float normal = fl*a.u + fr*b.u + (sr*pl-sl*pr)/(sr-sl);
    float tangent = fl*a.v + fr*b.v;
    da.h -= fl+fr;
    db.h += fl+fr;
    (lateral ? da.x : da.y) -= normal-pl;
    (lateral ? db.x : db.y) += normal-pr;
    (lateral ? da.y : da.x) -= tangent;
    (lateral ? db.y : db.x) += tangent;
}

int main(int argc, char **argv) {
    if (argc != 3) return 1;
    ifstream input(argv[1]);
    int w, n;
    float dx;
    if (!(input >> w >> n >> dx) || w < 3 || n < 3 || dx <= 0) return 1;
    vector<float> grade(n);
    for (auto &s : grade) if (!(input >> s) || s < 0) return 1;
    vector<Cell> water(w*n);
    vector<Change> delta(w*n);
    for (auto &c : water) {
        if (!(input >> c.bed)) return 1;
        c.solid = c.bed > 0;
        c.h = max(0.f, -c.bed);
        c.v = c.solid ? 0.f : inlet_speed;
    }

    // Start the entire reach flowing, then relax pressure around the bed
    // and obstacles. Prescribe discharge at the inlet, allowing upstream
    // depth to adjust to backwater. Open outlet and slip side walls.
    Cell wall{0, 0, 0, 0, true};
    // Feed the course from a uniform, subcritical approach. Balance the
    // bed slope with friction at the inlet depth and prescribed discharge.
    float inlet_drag = g*grade[0]*water[w/2].h / sq(discharge / water[w/2].h);
    vector<float> approach(n);
    for (int j = 0; j < n; ++j) {
        float t = ramp((j*dx - 7.f)/12.f);
        approach[j] = 1.f - t*t*(3.f - 2.f*t);
    }
    float max_signal = 13;
    for (float time = 0; time < 240;) {
        float dt = 0.36f * dx / max_signal;
        time += dt;
        fill(delta.begin(), delta.end(), Change{});
        Change ghost{};
        for (int j = 0; j < n; ++j) {
            for (int i = 0; i < w; ++i) {
                int k = j*w+i;
                auto c = water[k];
                if (i == 0) face<true>(wall, c, ghost, delta[k]);
                if (j == 0) {
                    delta[k].h += discharge;
                    delta[k].y += discharge*discharge / c.h;
                }
                if (i+1 == w) face<true>(c, wall, delta[k], ghost);
                else face<true>(c, water[k+1], delta[k], delta[k+1]);
                if (j+1 == n) face<false>(c, c, delta[k], ghost);
                else face<false>(c, water[k+w], delta[k], delta[k+w]);
            }
        }
        max_signal = 0;
        for (int k = 0; k < w*n; ++k) {
            auto &c = water[k];
            if (c.solid) continue;
            float h = c.h + dt/dx * delta[k].h;
            if (!(h >= 0.f && h < 8.f)) {
                cerr << "Invalid depth " << h << " at cell " << k << " time " << time << " dt " << dt << " bed " << c.bed << " prev " << c.h << " " << c.u << " " << c.v << endl;
                return 2;
            }
            // A draining pocket can leave a very thin film over a sill.
            // Retain its mass but discard momentum below one millimetre.
            if (h < 0.001f) {
                c.h = h;
                c.u = c.v = 0;
                continue;
            }
            float u = (c.h*c.u + dt/dx * delta[k].x) / h;
            float v = (c.h*c.v + dt/dx * delta[k].y) / h + g*grade[k/w]*dt;
            // Shallow sheets feel more drag from exposed bed roughness.
            // At depth the submerged cobbles contribute much less.
            float roughness = 0.04f + 0.053f/(1.f + sq(sq(h/1.12f)));
            float drag = roughness + approach[k/w]*(inlet_drag - roughness);
            float damping = 1.f + dt*drag*sqrt(u*u + v*v)/h;
            c.h = h;
            c.u = u/damping;
            c.v = v/damping;
            if (!(abs(c.u)<20 && abs(c.v)<20)) {
                cerr << "Invalid speed at " << k << " time " << time << " depth " << h << " u " << c.u << " v " << c.v << endl;
                return 2;
            }
            max_signal = max(max_signal, abs(c.u)+abs(c.v)+2*sqrt(g*h));
        }
    }

    // A single datum relative to the river profile preserves the head
    // difference between reaches. Never re-level individual sections.
    vector<float> elevation(w*n);
    double sum_stage = 0;
    int wet = 0;
    for (auto c : water) if (!c.solid) {
        sum_stage += c.bed + c.h;
        ++wet;
    }
    float datum = sum_stage / wet;
    for (int k = 0; k < w*n; ++k) {
        auto c = water[k];
        if (!c.solid) elevation[k] = c.bed + c.h - datum;
    }
    // Continue the surface through every rock, one ring at a time. A cell left
    // at zero draws a level plate where the river is above or below the datum.
    vector<char> filled(w*n);
    for (int k = 0; k < w*n; ++k) filled[k] = !water[k].solid;
    for (bool growing = true; growing;) {
        growing = false;
        auto known = filled;
        for (int j = 0; j < n; ++j) for (int i = 0; i < w; ++i) {
            int k = j*w+i;
            if (known[k]) continue;
            float sum = 0;
            int count = 0;
            auto add = [&](int q) { if (known[q]) { sum += elevation[q]; ++count; } };
            if (i > 0) add(k-1);
            if (i+1 < w) add(k+1);
            if (j > 0) add(k-w);
            if (j+1 < n) add(k+w);
            if (!count) continue;
            elevation[k] = sum/count;
            filled[k] = growing = true;
        }
    }

    // Breaking fronts compress the flow. Shear sheds foam down the sides
    // of boulders. Backtrace bubbles with the solved current as they decay.
    vector<float> source(w*n), foam(w*n), next(w*n);
    for (int j = 1; j < n-1; ++j) for (int i = 1; i < w-1; ++i) {
        int k = j*w+i;
        auto c = water[k];
        if (c.solid) continue;
        auto l = water[k-1], r = water[k+1], a = water[k-w], b = water[k+w];
        float compression = (l.u-r.u + a.v-b.v)/(2*dx);
        float shear = abs(r.v-l.v + a.u-b.u)/(2*dx);
        float froude = sqrt((sq(c.u)+sq(c.v))/(g*max(c.h, 0.001f)));
        float steep = sqrt(sq(elevation[k+1]-elevation[k-1])+sq(elevation[k+w]-elevation[k-w]))/(2*dx);
        source[k] = ramp(0.44f*compression + 0.29f*shear + steep*froude*0.88f - 0.16f);
    }
    for (int step = 0; step < 44; ++step) {
        for (int j = 1; j < n-1; ++j) for (int i = 1; i < w-1; ++i) {
            int k = j*w+i;
            if (water[k].solid) continue;
            float x = clamp(i-0.05f*water[k].u/dx, 0.f, w-1.001f);
            float y = clamp(j-0.05f*water[k].v/dx, 0.f, n-1.001f);
            int q = int(y)*w+int(x);
            float s = x-int(x), t = y-int(y);
            float old = (1-t)*((1-s)*foam[q]+s*foam[q+1]) + t*((1-s)*foam[q+w]+s*foam[q+w+1]);
            next[k] = max(source[k], 0.915f*old);
        }
        swap(foam,next);
    }
    ofstream out(argv[2], ios::binary);
    for (int k = 0; k < w*n; ++k) {
        auto c = water[k];
        float data[] = {elevation[k], c.h, c.u, c.v};
        out.write(reinterpret_cast<const char*>(data), sizeof(data));
    }
    out.write(reinterpret_cast<const char*>(foam.data()), foam.size()*sizeof(float));
    return out.good() ? 0 : 3;
}
