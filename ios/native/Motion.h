#pragma once
// Pure calculations shared with the host-side tests.
static inline double YClamp(double x, double a, double b) {
    return x < a ? a : x > b ? b : x;
}
static inline double YAbs(double x) {
    return x < 0 ? -x : x;
}
static inline double YResistance(double x, double lo, double hi) {
    double limit = YClamp(x, lo, hi), d = x - limit;
    return limit + d * 0.55 / (1 + YAbs(d) * 0.55 / 90);
}
static inline void YSpring(double *position, double *speed, double target, double dt, double damping) {
    // 0.30 s response. Use elapsed time, not a fixed step per frame.
    const double w = 20.943951;
    for (double t = YClamp(dt, 0, .05); t > 0; t -= .003) {
        double h = t < .003 ? t : .003;
        *speed -= h * (w * w * (*position - target) + 2 * damping * w * (*speed));
        *position += h * (*speed);
    }
}
static inline double YSnap(double height, double speed, double folded, double medium, double high) {
    double projected = height + speed * .20;
    return projected < (folded + medium) / 2 ? folded : projected < (medium + high) / 2 ? medium : high;
}
static inline int YFresh(double radius, double age) {
    return __builtin_isfinite(radius) && radius >= 0 && age >= -3 && age <= 15;
}
typedef struct {
    double along, gap, score;
} YMatch;
static inline void YConsider(YMatch *match, double x, double y, double dx, double dy, double length,
                             double start, double last) {
    if (length < .01)
        return;
    double t = YClamp((x * dx + y * dy) / (length * length), 0, 1);
    double a = x - t * dx, b = y - t * dy;
    double gap = __builtin_sqrt(a * a + b * b), along = start + t * length;
    // Penalize jumps between nearby roads or the two sides of a hairpin.
    double score = gap + YClamp(YAbs(along - last) - 80, 0, 500) * .09;
    if (score < match->score)
        *match = (YMatch){along, gap, score};
}
