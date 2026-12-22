// Records what Bandmate's engine plays along to a file, with the app's own engine and settings.
// The engine reads a file only as fast as its output is taken, so a slow machine skips nothing.
//   bandmate_sound_test <magenta home> <seconds> <song> <role 0 bass, 1 drums, 6 all> <prompt> <out.wav>
#import <Foundation/Foundation.h>
#include <chrono>
#include <thread>
#include <vector>
#include "HelloA2aProcessor.h"
#import "HelloA2aExport.h"

int main(int argc, char** argv) {
    if (argc != 7) return 2;
    @autoreleasepool {
        std::string home = argv[1];
        double seconds = atof(argv[2]);
        static hello_a2a::HelloA2aProcessor p;
        hello_a2a::HelloA2aProcessor::Config c;
        c.model_dir = home + "/models/mrt3_base";
        c.resources_dir = home + "/resources";
        c.audio_encoder_path = c.resources_dir + "/spectrostream/spectrostream_encoder_step.mlxfn";
        c.input_file_path = argv[3];
        // What HelloA2aController reads from mrt3_base's own metadata.
        c.has_cfg = false;
        c.distilled = true;
        c.dad_alpha = true;
        c.role_conditioning = true;
        std::string error = p.init(c);
        if (!error.empty()) { printf("RESULT init failed: %s\n", error.c_str()); return 1; }
        static std::atomic<int> prompt{-1};
        p.set_prompt_completion_callback([](int status) { prompt = status; });
        p.target_role().store(atoi(argv[4]));
        p.set_text_prompt(argv[5]);
        for (int i = 0; i < 1200 && prompt < 0; i++) std::this_thread::sleep_for(std::chrono::milliseconds(100));
        printf("RESULT prompt status %d\n", prompt.load());
        p.start_and_prime(300000);
        p.paused().store(false);

        std::vector<float> scratch(1920);
        size_t steps = 0;
        double first = -1, stepMs = 0;
        auto start = std::chrono::steady_clock::now();
        auto elapsed = [&] { return std::chrono::duration<double>(std::chrono::steady_clock::now() - start).count(); };
        while (p.is_running() && steps < seconds * 25 && elapsed() < 1200) {
            if (std::min(p.ring_L().available(), p.ring_R().available()) >= scratch.size()) {
                p.ring_L().read(scratch.data(), scratch.size());
                p.ring_R().read(scratch.data(), scratch.size());
                if (first < 0) first = elapsed();
                stepMs += p.metrics().frame_ms.load();
                steps++;
            } else {
                std::this_thread::sleep_for(std::chrono::microseconds(500));
            }
        }
        double took = elapsed();
        printf("RESULT %.1f s of music in %.1f s; %.0f ms a step, live needs 40 ms or less\n",
               steps / 25.0, took, steps ? stepMs / steps : 0);
        BOOL saved = HelloA2aSaveAudio(&p, [NSURL fileURLWithPath:@(argv[6])]);
        p.stop();
        fflush(stdout);
        _exit(saved && steps >= seconds * 25 ? 0 : 1);
    }
}
