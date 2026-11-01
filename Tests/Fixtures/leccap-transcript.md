## Timestamped transcript (made up for TEST 101)

[00:00] Alright, let's get started. Welcome back to TEST 101.
[00:06] Quick reminders first. The problem set is due Friday at noon.
[00:13] Professor Examplesen will post the slides after class today.
[00:20] Last time we talked about arrays and why lookups are fast.
[00:27] Today is about hash tables, and the first thing to notice is collisions.
[00:35] I- I think the picture on the board will help here.
[00:42] Say we have eight buckets, and we hash each key into one of them.
[00:49] If two keys land in the same bucket, we get a collision.
[00:56] We try, we try again with the next bucket. That's linear probing.
[01:04] Now a different approach is chaining, where each bucket holds a list.
[01:11] That's the idea, that's the idea, and it's simple to build.
[01:18] Chaining is easy to write, but the lists can get long.
[01:25] Quorbit is the name we use for the structure in the homework.
[01:32] The Quorblet keeps its keys sorted inside each bucket.
[01:39] Let's look at a small example on the board now.
[01:46] Insert seven, then three, then twelve, and watch the buckets.
[01:53] Seven goes in bucket seven, and three goes in bucket three.
[02:00] Twelve hashes to bucket four, because twelve mod eight is four.
[02:07] Any questions so far? No? Good, keep going.
[02:14] So the thing to remember is, so the thing to remember is,
[02:19] so the thing to remember is, so the thing to remember is,
[02:24] that the load factor drives most of the performance.
[02:31] The load factor is the number of keys divided by the number of buckets.
[02:38] Mango DB uses the same idea under the hood for its indexes.
[02:45] We will compare that with a real database in a couple of weeks.
[02:52] Okay.
[02:53] Okay.
[02:54] Okay.
[02:55] Okay.
[02:56] Okay.
[02:57] Okay.
[02:58] Sorry, that was a long pause while I found my notes.
[03:05] Where was I? Right, resizing. When the table gets too full, we double it.
[03:13] Doubling costs a lot once, but it is cheap on average.
[03:20] We try, we try, and then we give up and rehash everything.
[03:27] Let's see that on the board with a table of eight slots.
[03:34] Each slot holds one key, and the next free slot takes the overflow.
[03:41] Quick check: what happens when we delete a key? Anyone?
[03:48] Okay, I see a hand in the back. Go ahead.
[03:55] Student: you have to leave a marker, or the probe chain breaks.
[04:02] Exactly. That marker is often called a tombstone, and it stays until we rehash.
[04:09] No, no, no, no, that's the wrong picture. Let's redraw it.
[04:16] Redraw the table with the tombstone in slot three.
[04:23] A lookup skips tombstones and keeps probing until it finds the key or an empty slot.
[04:30] Insertion can reuse a tombstone, which saves space.
[04:37] Here is the new slide with the probing order for each key.
[04:44] MangoDB is a document store, so its hash indexes behave similarly.
[04:51] Wait, let me double check that point before we move on.
[04:58] Professor Examplesen said the same thing in office hours.
[05:05] Office hours are Tuesday afternoon, in the usual room.
[05:12] Any last questions on hashing before the quiz? Nobody? Okay then.
[05:19] Let's do a quick exercise with a partner for five minutes.
[05:26] Hash the keys nine, four, and fifteen into a table of size five.
[05:33] Write down the probe order for each key, then compare with your partner.
[05:40] I'll set a timer, and we will come back and go over the answers.
[05:47] While you work, here is a reminder about the late policy.
[05:54] Late homework loses ten percent per day, up to three days.
[06:01] After three days the submission closes, and we grade what we have.
[06:08] Dana Exampleson runs the lab on Thursdays, so ask her about the autograder.
[06:15] The autograder checks the output format, not your style.
[06:22] Style still matters for the written part, so write clearly.
[06:29] Good. Let's come back together and go over the answers.
[06:36] Nine hashes to slot four, so it goes right there.
[06:43] Four hashes to slot four too, so it probes to slot five.
[06:50] Fifteen hashes to slot zero, which is empty, so it goes there.
[06:57] Any trouble with that? Good, that's what I expected.
[07:04] Okay, next topic. We are moving to open addressing versus chaining.
[07:11] Open addressing keeps everything in one array, which is cache friendly.
[07:18] Chaining uses pointers, so it can grow without rehashing right away.
[07:25] Each approach has a cost, and Zan thrux trades speed for memory.
[07:32] Quorblet tables in the homework use open addressing, so read the spec carefully.
[07:39] The spec asks for a load factor below point seven five.
[07:46] If you go above that, rehash into a table about twice as large.
[07:53] Here is a question for the discussion board this week.
[08:00] Why does a tombstone make deletion slower over time?
[08:07] Post your answer before Wednesday, and read two classmates' answers.
[08:14] That's it for today. Thanks, and see you Thursday.
[08:21] The slides are on the course site, posted by Professor Examplesen.
[08:28] Stay for a minute if you have a question about the quiz.
[08:35] The quiz covers hashing, probing, and the load factor. That's all.
