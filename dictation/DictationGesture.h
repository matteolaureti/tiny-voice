#pragma once

// One microphone session spans both taps. Only a short first tap can defer
// finalization. A regular hold goes straight through the existing release path.
class DictationGesture {
    enum Phase { Idle, Held, Gap, SecondDown, Locked };
    Phase phase = Idle;
    double pressed = 0, deadline = 0;
    bool enabled = false;

  public:
    enum Action { Ignore, Wait, Lock, Finish };
    static constexpr double tapLimit = .22;
    static constexpr double gapLimit = .30;

    void begin(double now, bool handsFree) {
        enabled = handsFree;
        pressed = now;
        phase = Held;
    }
    bool locked() const { return phase == SecondDown || phase == Locked; }
    bool waiting() const { return phase == Gap; }
    void reset() { phase = Idle; }

    Action edge(bool down, double now) {
        switch (phase) {
        case Held:
            if (down)
                return Ignore;
            if (enabled && now - pressed <= tapLimit) {
                deadline = now + gapLimit;
                phase = Gap;
                return Wait;
            }
            break;
        case Gap:
            if (!down)
                return Ignore;
            if (now <= deadline) {
                phase = SecondDown;
                return Lock;
            }
            break;
        case SecondDown:
            if (!down)
                phase = Locked;
            return Ignore;
        case Locked:
            if (!down)
                return Ignore;
            break;
        case Idle:
            return Ignore;
        }
        reset();
        return Finish;
    }
};
