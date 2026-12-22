// Uruchamia Node (nodejs-mobile) w procesie serwera. Wyjście błędów trafia do pliku dziennika.
#include <jni.h>
#include <fcntl.h>
#include <unistd.h>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>
#include "node.h"
extern "C" JNIEXPORT jint JNICALL Java_pl_sknexilis_rengerserwer_SerwerService_uruchomNode(JNIEnv* env, jclass, jobjectArray args, jstring dziennik) {
  const char* d = env->GetStringUTFChars(dziennik, nullptr);
  int f = open(d, O_CREAT | O_WRONLY | O_APPEND, 0600);
  if (f >= 0) { dup2(f, 1); dup2(f, 2); close(f); }
  env->ReleaseStringUTFChars(dziennik, d);
  // libuv wymaga argumentów w jednym ciągłym bloku pamięci
  jsize n = env->GetArrayLength(args); std::vector<std::string> v; size_t ile = 0;
  for (jsize i = 0; i < n; i++) { auto s = (jstring)env->GetObjectArrayElement(args, i); const char* c = env->GetStringUTFChars(s, nullptr); v.emplace_back(c); ile += v.back().size() + 1; env->ReleaseStringUTFChars(s, c); }
  char* blok = (char*)calloc(ile, 1); std::vector<char*> argv; char* p = blok;
  for (auto& s : v) { memcpy(p, s.c_str(), s.size() + 1); argv.push_back(p); p += s.size() + 1; }
  argv.push_back(nullptr);
  return node::Start((int)n, argv.data());
}
