#include <windows.h>
#include <mfapi.h>
#include <mfidl.h>
#include <mfreadwrite.h>
#include <wrl/client.h>
#include <cstdio>
#include <cstdint>

using Microsoft::WRL::ComPtr;

// Synchronous Media Foundation reads run on a dedicated Dart isolate.
static int Decode(const wchar_t* input, FILE* output, const wchar_t* stop) {
  const DWORD audio = static_cast<DWORD>(MF_SOURCE_READER_FIRST_AUDIO_STREAM);
  const DWORD all = static_cast<DWORD>(MF_SOURCE_READER_ALL_STREAMS);
  ComPtr<IMFSourceReader> reader;
  ComPtr<IMFMediaType> pcm;
  if (FAILED(MFCreateSourceReaderFromURL(input, nullptr, &reader)) ||
      FAILED(reader->SetStreamSelection(all, FALSE)) ||
      FAILED(reader->SetStreamSelection(audio, TRUE)) ||
      FAILED(MFCreateMediaType(&pcm)) ||
      FAILED(pcm->SetGUID(MF_MT_MAJOR_TYPE, MFMediaType_Audio)) ||
      FAILED(pcm->SetGUID(MF_MT_SUBTYPE, MFAudioFormat_PCM)) ||
      FAILED(pcm->SetUINT32(MF_MT_AUDIO_BITS_PER_SAMPLE, 16)) ||
      FAILED(reader->SetCurrentMediaType(audio, nullptr, pcm.Get()))) return 0;
  ComPtr<IMFMediaType> actual;
  if (FAILED(reader->GetCurrentMediaType(audio, &actual))) return 0;
  const UINT32 channels = MFGetAttributeUINT32(actual.Get(), MF_MT_AUDIO_NUM_CHANNELS, 0);
  const UINT32 rate = MFGetAttributeUINT32(actual.Get(), MF_MT_AUDIO_SAMPLES_PER_SECOND, 0);
  if (rate < 8000 || rate > 192000 || !channels || channels > 8 ||
      MFGetAttributeUINT32(actual.Get(), MF_MT_AUDIO_BITS_PER_SAMPLE, 0) != 16) return 0;

  uint64_t total = 0;
  const uint64_t max_bytes = 6ULL * 3600 * rate * channels * 2;
  while (GetFileAttributesW(stop) == INVALID_FILE_ATTRIBUTES) {
    DWORD flags = 0;
    ComPtr<IMFSample> sample;
    if (FAILED(reader->ReadSample(audio, 0, nullptr, &flags, nullptr, &sample)) ||
        (flags & (MF_SOURCE_READERF_ERROR | MF_SOURCE_READERF_CURRENTMEDIATYPECHANGED))) return 0;
    if (sample) {
      ComPtr<IMFMediaBuffer> data;
      BYTE* buffer = nullptr;
      DWORD bytes = 0;
      if (FAILED(sample->ConvertToContiguousBuffer(&data)) ||
          FAILED(data->Lock(&buffer, nullptr, &bytes))) return 0;
      const size_t written = fwrite(buffer, 1, bytes, output);
      data->Unlock();
      total += written;
      if (written != bytes || total > max_bytes) return 0;
    }
    if (flags & MF_SOURCE_READERF_ENDOFSTREAM)
      return total ? static_cast<int>(rate * 16 + channels) : 0;
  }
  return 0;
}

extern "C" __declspec(dllexport) int32_t DecodeBriefAudio(
    const wchar_t* input, const wchar_t* output, const wchar_t* stop) {
  const HRESULT hr = CoInitializeEx(nullptr, COINIT_MULTITHREADED);
  if (FAILED(hr) && hr != RPC_E_CHANGED_MODE) return 0;
  int result = 0;
  if (SUCCEEDED(MFStartup(MF_VERSION))) {
    FILE* file = nullptr;
    if (_wfopen_s(&file, output, L"wb") == 0 && file != nullptr) {
      result = Decode(input, file, stop);
      if (fclose(file)) result = 0;
    }
    MFShutdown();
  }
  if (SUCCEEDED(hr)) CoUninitialize();
  return result;
}
