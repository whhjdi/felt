// One recognizer per process. Framed stdin: 16 kHz mono s16le, stdout: UTF-8.
#include <sherpa-onnx/c-api/c-api.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/sysctl.h>

enum { rate = 16000, max_samples = 301 * rate };

// Prefer a quiet 40 ms window near the end of each long segment.
static int boundary(const float *samples, int remaining) {
  if (remaining <= 24 * rate) return remaining;
  int best = 20 * rate;
  float minimum = 1e9f;
  for (int i = 18 * rate; i < 23 * rate; i += 320) {
    float energy = 0;
    for (int j = i - 320; j < i + 320; j++) energy += samples[j] * samples[j];
    if (energy <= minimum) {
      best = i;
      minimum = energy;
    }
  }
  return best;
}

int main(int argc, char **argv) {
  if (argc < 5) return 2;
  SherpaOnnxOfflineRecognizerConfig config = {0};
  config.feat_config.sample_rate = rate;
  config.feat_config.feature_dim = 80;
  config.decoding_method = "greedy_search";
  SherpaOnnxOfflineModelConfig *m = &config.model_config;
  m->num_threads = 4;
  m->provider = "cpu";
  if (strcmp(argv[1], "sense") == 0 && argc == 5) {
    // Scale SenseVoice to the available performance cores. Keep the previous
    // thread count for unbenchmarked backends and machines without this key.
    int cores = 0;
    size_t size = sizeof(cores);
    if (sysctlbyname("hw.perflevel0.physicalcpu", &cores, &size, NULL, 0) == 0 && cores > 4)
      m->num_threads = cores < 8 ? cores : 8;
    m->sense_voice.model = argv[3];
    m->tokens = argv[4];
    m->sense_voice.language = argv[2];
    m->sense_voice.use_itn = 1;
  } else if (strcmp(argv[1], "whisper") == 0 && argc == 6) {
    m->whisper.encoder = argv[3];
    m->whisper.decoder = argv[4];
    m->tokens = argv[5];
    m->whisper.language = strcmp(argv[2], "auto") == 0 ? "" : argv[2];
    m->whisper.task = "transcribe";
    m->whisper.tail_paddings = -1;
  } else if (strcmp(argv[1], "qwen") == 0 && argc == 7) {
    config.feat_config.feature_dim = 128;
    m->qwen3_asr.conv_frontend = argv[3];
    m->qwen3_asr.encoder = argv[4];
    m->qwen3_asr.decoder = argv[5];
    m->qwen3_asr.tokenizer = argv[6];
    m->qwen3_asr.max_total_len = 512;
    m->qwen3_asr.max_new_tokens = 224;
    m->qwen3_asr.temperature = 1e-6f;
    m->qwen3_asr.top_p = 0.8f;
    m->qwen3_asr.seed = 42;
  } else return 2;

  const SherpaOnnxOfflineRecognizer *r = SherpaOnnxCreateOfflineRecognizer(&config);
  if (!r) return 4;

  // Frames start with a little-endian byte count. A zero frame ends one
  // utterance (or probes readiness) and receives exactly one framed reply.
  // Retain only the undecoded tail, never a previous utterance's stream.
  enum { window = 24 * rate, max_reply = 1024 * 1024 };
  float *samples = malloc((window + 1) * sizeof(float));
  char *text = malloc(max_reply);
  if (!samples || !text) return 3;
  int n = 0, total = 0;
  uint32_t used = 0, bytes;
  while (fread(&bytes, sizeof(bytes), 1, stdin) == 1) {
    if ((bytes & 1) || bytes / 2 > (uint32_t)(max_samples - total)) return 3;
    int remaining = bytes / 2;
    total += remaining;
    do {
      int16_t buffer[8192];
      int amount = remaining < 8192 ? remaining : 8192;
      if (amount > window + 1 - n) amount = window + 1 - n;
      if (fread(buffer, sizeof(int16_t), amount, stdin) != (size_t)amount) return 3;
      for (int i = 0; i < amount; ++i) samples[n++] = buffer[i] / 32768.0f;
      remaining -= amount;
      if (!n || (bytes && n <= window)) continue;

      int length = boundary(samples, n);
      const SherpaOnnxOfflineStream *s = SherpaOnnxCreateOfflineStream(r);
      if (!s) return 5;
      SherpaOnnxAcceptWaveformOffline(s, rate, samples, length);
      SherpaOnnxDecodeOfflineStream(r, s);
      const SherpaOnnxOfflineRecognizerResult *result = SherpaOnnxGetOfflineStreamResult(s);
      if (!result || !result->text) return 6;
      size_t size = strlen(result->text);
      if (size) {
        if (used + size + 1 > max_reply) return 6;
        if (used) text[used++] = '\n';
        memcpy(text + used, result->text, size);
        used += size;
      }
      SherpaOnnxDestroyOfflineRecognizerResult(result);
      SherpaOnnxDestroyOfflineStream(s);
      n -= length;
      memmove(samples, samples + length, n * sizeof(float));
      memset(samples + n, 0, length * sizeof(float));
    } while (remaining);
    if (bytes) continue;
    if (fwrite(&used, sizeof(used), 1, stdout) != 1 ||
        fwrite(text, 1, used, stdout) != used || fflush(stdout)) return 7;
    memset(text, 0, used);
    total = used = 0;
  }
  free(text);
  free(samples);
  SherpaOnnxDestroyOfflineRecognizer(r);
  return 0;
}
