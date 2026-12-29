#import "SovereignNote.h"

// A video as a note. No hooks: it is opened from "What was said", which knows the video.
//
// Read from TikTok, checked in 48.3.0:
//   AWEAwemeModel.lineBreakCaptionJSONString   a JSON list with the lines of the caption; on
//                                              4 of the 13 videos of the first map

%ctor {
	[SovNote install];
}
