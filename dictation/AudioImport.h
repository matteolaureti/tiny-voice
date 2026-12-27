#import <Foundation/Foundation.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

NSArray<UTType *> *audioFileTypes(void);

// The consumer runs synchronously on the caller's worker queue. Samples are
// mono Float32 at 16 kHz. A negative fraction means duration is unavailable.
typedef BOOL (^AudioConsumer)(const float *samples, size_t count, double fraction);
BOOL readAudioFile(NSURL *url, AudioConsumer consume);

// Optional fallback. The UI must ask before running this external program.
NSURL *localFFmpeg(void);
BOOL readAudioWithFFmpeg(NSURL *program, NSURL *url, NSProgress *progress, AudioConsumer consume);
