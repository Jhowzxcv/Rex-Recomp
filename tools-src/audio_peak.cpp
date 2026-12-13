// Generator Rex Recompiled — autor: Jhowzxcv (https://github.com/Jhowzxcv)
// audio_peak: mede o pico de áudio das sessões de um processo (Windows Core Audio),
// para provar que o jogo está tocando som sem depender de alguém ouvir.
//
// Uso: audio_peak <pid> <segundos> [intervalo_ms]
// Saída: uma linha por amostra "t_ms pico" (0..1, maior pico entre as sessões do pid)
// e um resumo "amostras=N com_som=M pico_max=X". Código 0 = alguma amostra > 0.001.
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <audiopolicy.h>
#include <endpointvolume.h>
#include <mmdeviceapi.h>

#include <cstdio>
#include <cstdlib>
#include <vector>

template <typename T>
static void Release(T*& p) {
  if (p) {
    p->Release();
    p = nullptr;
  }
}

// Maior pico entre as sessões de áudio do processo, em todos os dispositivos de saída ativos.
static float PeakForPid(IMMDeviceEnumerator* devices, DWORD pid, int* sessions_found) {
  float best = 0.0f;
  *sessions_found = 0;
  IMMDeviceCollection* list = nullptr;
  if (FAILED(devices->EnumAudioEndpoints(eRender, DEVICE_STATE_ACTIVE, &list))) return 0.0f;
  UINT count = 0;
  list->GetCount(&count);
  for (UINT d = 0; d < count; ++d) {
    IMMDevice* device = nullptr;
    IAudioSessionManager2* manager = nullptr;
    IAudioSessionEnumerator* sessions = nullptr;
    if (SUCCEEDED(list->Item(d, &device)) &&
        SUCCEEDED(device->Activate(__uuidof(IAudioSessionManager2), CLSCTX_ALL, nullptr,
                                   reinterpret_cast<void**>(&manager))) &&
        SUCCEEDED(manager->GetSessionEnumerator(&sessions))) {
      int n = 0;
      sessions->GetCount(&n);
      for (int i = 0; i < n; ++i) {
        IAudioSessionControl* control = nullptr;
        IAudioSessionControl2* control2 = nullptr;
        IAudioMeterInformation* meter = nullptr;
        DWORD session_pid = 0;
        if (SUCCEEDED(sessions->GetSession(i, &control)) &&
            SUCCEEDED(control->QueryInterface(__uuidof(IAudioSessionControl2),
                                              reinterpret_cast<void**>(&control2))) &&
            SUCCEEDED(control2->GetProcessId(&session_pid)) && session_pid == pid &&
            SUCCEEDED(control->QueryInterface(__uuidof(IAudioMeterInformation),
                                              reinterpret_cast<void**>(&meter)))) {
          float peak = 0.0f;
          if (SUCCEEDED(meter->GetPeakValue(&peak)) && peak > best) best = peak;
          ++*sessions_found;
        }
        Release(meter);
        Release(control2);
        Release(control);
      }
    }
    Release(sessions);
    Release(manager);
    Release(device);
  }
  Release(list);
  return best;
}

int main(int argc, char** argv) {
  if (argc < 3) {
    std::fprintf(stderr, "uso: audio_peak <pid> <segundos> [intervalo_ms]\n");
    return 64;
  }
  const DWORD pid = static_cast<DWORD>(std::strtoul(argv[1], nullptr, 10));
  const double seconds = std::atof(argv[2]);
  const int interval = argc > 3 ? std::atoi(argv[3]) : 250;
  if (FAILED(CoInitializeEx(nullptr, COINIT_MULTITHREADED))) return 1;
  IMMDeviceEnumerator* devices = nullptr;
  if (FAILED(CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr, CLSCTX_ALL,
                              __uuidof(IMMDeviceEnumerator), reinterpret_cast<void**>(&devices)))) {
    std::fprintf(stderr, "sem MMDeviceEnumerator\n");
    return 1;
  }
  const ULONGLONG start = GetTickCount64();
  int samples = 0, loud = 0, max_sessions = 0;
  float max_peak = 0.0f;
  while (GetTickCount64() - start < static_cast<ULONGLONG>(seconds * 1000.0)) {
    int sessions = 0;
    const float peak = PeakForPid(devices, pid, &sessions);
    if (sessions > max_sessions) max_sessions = sessions;
    ++samples;
    if (peak > 0.001f) ++loud;
    if (peak > max_peak) max_peak = peak;
    std::printf("%llu %.4f\n", GetTickCount64() - start, peak);
    std::fflush(stdout);
    Sleep(static_cast<DWORD>(interval));
  }
  std::printf("amostras=%d com_som=%d pico_max=%.4f sessoes=%d\n", samples, loud, max_peak,
              max_sessions);
  Release(devices);
  CoUninitialize();
  return loud > 0 ? 0 : 2;
}
