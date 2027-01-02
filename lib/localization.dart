// App + news localization.
//
// Two parts:
//  1. [AppStrings] — UI chrome strings for the 8 picker languages
//     (English source, others translated; missing keys fall back to
//     English so the UI never shows a raw key).
//  2. [TranslationService] + [TranslatedText] — runtime news-text
//     translation (headline/summary) via free no-key MT endpoints
//     (Google gtx first, MyMemory fallback), cached in memory per
//     language+text. On any failure the source (English) text shows.

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'language_fonts.dart';
import 'models.dart';

/// Picker display name (as stored in AppState.language) -> MT code.
const Map<String, String> _languageCodes = {
  'English': 'en',
  'తెలుగు': 'te',
  'हिन्दी': 'hi',
  'தமிழ்': 'ta',
  'ಕನ್ನಡ': 'kn',
  'മലയാളം': 'ml',
  'मराठी': 'mr',
  'বাংলা': 'bn',
};

/// Display names of every app language, in picker order.
final List<String> appLanguages = _languageCodes.keys.toList();

String languageCodeForDisplay(String display) =>
    _languageCodes[display] ?? 'en';

const Map<String, String> _en = {
  'read_source': 'Read source',
  'save_action': 'Save',
  'nav_news': 'News',
  'nav_chats': 'Chats',
  'nav_post': 'Post',
  'nav_saved': 'Saved',
  'nav_me': 'Me',
  'search_news': 'Search news',
  'search_topics_sub': 'Topics, people, places',
  'search_label': 'Search',
  'search_hint': 'Topic, keyword, or @handle',
  'search_empty_hint': 'Search by topic, keyword, place, or @handle.',
  'nothing_found': 'Nothing found for "{q}"',
  'categories': 'Categories',
  'your_goal': 'Your goal',
  'goal_question': 'What do you want to become?',
  'goal_desc': 'Set a goal and your feed focuses on matching stories, motivation and real journeys.',
  'goal_hint': 'e.g. I want to become a Cricketer',
  'set_my_goal': 'Set my goal',
  'reset_algorithm': 'Reset algorithm',
  'your_interests': 'INTERESTS',
  'goal_filtered_note':
      'Feed is filtered to these interests only — no other distractions.',
  'goal_set_msg': 'Goal set — feed filtered to your interests. Use Reset algorithm anytime to clear it.',
  'no_match_msg': 'No stories match "{prompt}" yet — showing latest news. Matching stories will appear here as they are published.',
  'algorithm_reset_msg': 'Algorithm reset — back to the normal feed.',
  'empty_title': 'Nothing here yet',
  'following_empty': 'In Following, you see cards by people you follow, plus your saved cards. Tap an author to visit their profile and follow them.',
  'browse_all': 'Browse all news',
  'clear_goal_browse': 'Clear goal & browse all',
  'cat_all': 'All News',
  'cat_local': 'Local News',
  'cat_stock': 'Stock Market',
  'cat_sports': 'Sports',
  'cat_movies': 'Movies',
  'cat_tech': 'Tech',
  'cat_following': 'Following',
  'profile_title': 'Profile',
  'citizen_reporter': 'Citizen reporter',
  'continue_google': 'Continue with Google',
  'signed_in_google': 'Signed in with Google',
  'sign_out': 'Sign out',
  'account': 'Account',
  'install_title': 'Install InstaNews app',
  'install_sub':
      'Add InstaNews to your home screen for a full-screen experience.',
  'install_sub_alt': 'Open instanews.live in Chrome/Edge, then use the browser Install option.',
  'installed_title': 'InstaNews is installed',
  'installed_sub':
      'You are using the installed app. No browser bars — just the news.',
  'install_app': 'Install app',
  'installed': 'Installed',
  'invite_friends': 'Invite friends',
  'invite_sub': 'Share InstaNews with your friends.',
  'copy_invite_link': 'Copy invite link',
  'invite_link_copied': 'Invite link copied',
  'whatsapp': 'WhatsApp',
  'liked': 'Liked',
  'saved': 'Saved',
  'commented': 'Commented',
  'followers': 'Followers',
  'posts': 'Posts',
  'my_posts': 'My posts',
  'no_posts_yet':
      'No posts yet — tap the Post tab and publish your first news.',
  'views': 'Views',
  'likes': 'Likes',
  'comments': 'Comments',
  'shares': 'Shares',
  'recently_viewed': 'Recently viewed',
  'nothing_viewed': 'Nothing viewed yet — swipe through the feed.',
  'your_activity': 'Your activity',
  'activity_sub': 'Your views and shares this session.',
  'viewed': 'Viewed',
  'shared': 'Shared',
  'messages_title': 'Messages',
  'tagline': 'Short news, swiped in seconds',
  'photo_prefix': 'Photo',
  'goal_suffix': 'Goal',
  'welcome_title': 'Welcome to InstaNews',
  'post_news_title': 'Post news',
  'edit_username': 'Edit username',
  'username_label': 'Username',
  'username_rules_hint':
      '3–20 chars · letters, numbers, . _ & · starts with a letter',
  'username_taken': 'This username is already taken',
  'username_vulgar':
      'This username contains a vulgar word. Please choose another.',
  'username_invalid': 'Invalid username',
  'username_cooldown':
      'Only one username update per day. You can change it again in {time}.',
  'username_updated': 'Username updated to {handle}',
  'sign_in_to_edit': 'Sign in with Google to choose a username.',
  'username_save': 'Save',
  'username_cancel': 'Cancel',
  'continue_guest': 'Continue as guest',
  'where_title': 'Where do you live?',
  'where_sub':
      'News from your area comes first, and the app switches to your language.',
  'use_location': 'Use my location',
  'choose_state': 'Choose your state or city',
  'location_failed': 'Could not get your location. Choose your state below.',
  'location_private': 'Your location stays on this phone.',
  'language': 'Language',
  'next': 'Next',
  'topics': 'Topics',
  'topics_title': 'What do you want to read?',
  'topics_sub': 'Choose at least one. These come first in your feed.',
  'start_reading': 'Start reading',
  'search_place': 'Search state or city',
  'all_india': 'All India',
  'cat_jobs': 'Jobs',
  'job_role': 'Job',
  'vacancies': 'Vacancies',
  'eligibility': 'Eligibility',
  'start_date': 'Start date',
  'last_date': 'Last date',
  'fee': 'Fee',
  'see_notice': 'See official notice',
  'apply_now': 'Apply',
  'official_site': 'Official website',
  'job_warning': 'Check the official notice before you apply or pay any fee.',
  'follow': 'Follow',
  'notifications': 'Notifications',
  'mark_all_read': 'Mark all read',
  'all_caught_up': 'You are all caught up',
  'headline_hint': 'Headline',
  'story_hint': 'What happened? Who, where and when?',
  'add_photo': 'Add a photo',
  'take_photo': 'Take a photo',
  'choose_photo': 'Choose from gallery',
  'add_location': 'Add location',
  'post_note': 'Every post is checked before it appears in the feed, marked “User Submitted”.',
  'post_done': 'Sent. It appears in the feed once it is approved.',
  'post_failed':
      'Could not post right now. Try again later; your text is still here.',
  'photo_failed':
      'The photo could not be uploaded. Try again, or remove it and post.',
  'headline_empty': 'Write a headline.',
  'headline_long': 'Keep the headline to 10 words or fewer.',
  'story_short': 'Write at least 20 words. About 60 is best.',
  'post_limit':
      "You have reached today's limit of 10 posts. Try again tomorrow.",
  'signin_post': 'Sign in to post news',
  'signin_chat': 'Sign in to chat',
  'signin_chat_sub': 'Other readers cannot see your messages.',
  'search_people': 'Search name or @username',
  'no_chats': 'No chats yet. Search a friend by name or @username.',
  'suggested_people': 'Suggested people',
  'suggested_reporters': 'Reporters to follow',
  'sign_up': 'Sign up',
  'log_in': 'Log in',
  'sign_up_or_log_in': 'Sign up or log in',
  'create_account': 'Create account',
  'your_name': 'Your name',
  'password': 'Password',
  'have_account': 'Have an account? Log in',
  'new_here': 'New here? Create an account',
  'or': 'or',
  'password_note': 'We do not ask for your email or phone, so a forgotten password cannot be recovered. Keep it safe.',
  'password_short': 'Use at least 8 characters.',
  'password_same': 'The password must differ from the username.',
  'username_bad':
      'Use 3 to 20 English letters or numbers, starting with a letter.',
  'username_refused': 'This username is not allowed. Choose another.',
  'wrong_login': 'Wrong username or password.',
  'try_later': 'Could not do that right now. Please try again later.',
  'start_title': "Your city's news, in your language",
  'start_sub': 'Cricket, jobs, cinema, markets and more, each in 60 words.',
  'privacy': 'Privacy',
  'profile_picture': 'Profile picture',
  'own_photo': 'Choose a photo',
  'photo_needs_account': 'Log in to use your own photo.',
  'picture_failed': 'The picture could not be saved. Please try again.',
  'report_post': 'Report this post',
  'report_comment': 'Report this comment',
  'report_false': 'False or misleading',
  'report_photo': 'Wrong or misleading photo',
  'report_abuse': 'Hate or abuse',
  'report_adult': 'Violent or sexual',
  'report_spam': 'Spam or advertising',
  'report_copyright': 'Copied without permission',
  'report_other': 'Something else',
  'report_details': 'What is wrong?',
  'report_send': 'Send report',
  'report_thanks':
      'Thank you. We will check it, and you will not see it again.',
  'edit_comment': 'Edit comment',
  'delete_comment': 'Delete comment',
  'delete_post': 'Delete this post?',
  'delete_post_note': 'It will be removed for everyone, with its comments.',
  'post_deleted': 'Your post was deleted.',
  'edited': 'Edited',
  'delete': 'Delete',
  'cancel': 'Cancel',
  'save': 'Save',
  'ok': 'OK',
  'share': 'Share',
};

const Map<String, Map<String, String>> _localized = {
  'te': {
    'read_source': 'పూర్తి వార్త',
    'save_action': 'సేవ్',
    'nav_news': 'వార్తలు',
    'nav_chats': 'చాట్స్',
    'nav_post': 'పోస్ట్',
    'nav_saved': 'సేవ్ చేసినవి',
    'nav_me': 'నేను',
    'search_news': 'వార్తలు వెతకండి',
    'search_topics_sub': 'అంశాలు, వ్యక్తులు, స్థలాలు',
    'search_label': 'వెతకండి',
    'search_hint': 'అంశం, కీవర్డ్ లేదా @హ్యాండిల్',
    'search_empty_hint': 'అంశం, కీవర్డ్, స్థలం లేదా @హ్యాండిల్‌తో వెతకండి.',
    'nothing_found': '"{q}" కోసం ఏదీ దొరకలేదు',
    'categories': 'విభాగాలు',
    'your_goal': 'మీ లక్ష్యం',
    'goal_question': 'మీరు ఏమి అవ్వాలనుకుంటున్నారు?',
    'goal_desc': 'లక్ష్యం పెట్టండి, మీ ఫీడ్ అందుకు తగిన వార్తలు, ప్రేరణ మరియు నిజమైన జీవిత కథలపై దృష్టి పెడుతుంది.',
    'goal_hint': 'ఉదా. నేను క్రికెటర్ అవ్వాలనుకుంటున్నాను',
    'set_my_goal': 'నా లక్ష్యం పెట్టు',
    'reset_algorithm': 'అల్గోరిథం రీసెట్ చేయి',
    'your_interests': 'ఆసక్తులు',
    'goal_filtered_note':
        'ఫీడ్ ఈ ఆసక్తులకు మాత్రమే పరిమితం — ఇతర అంతరాయాలు లేవు.',
    'goal_set_msg': 'లక్ష్యం పెట్టబడింది — ఫీడ్ మీ ఆసక్తులకు ఫిల్టర్ అయింది. ఎప్పుడైనా క్లియర్ చేయడానికి రీసెట్ ఉపయోగించండి.',
    'no_match_msg': '"{prompt}" కు సరిపోయే వార్తలు ఇంకా లేవు — తాజా వార్తలు చూపుతున్నాము. సరిపోయే వార్తలు ప్రచురించినప్పుడు ఇక్కడ కనిపిస్తాయి.',
    'algorithm_reset_msg':
        'అల్గోరిథం రీసెట్ అయింది — సాధారణ ఫీడ్‌కు తిరిగి వెళ్ళండి.',
    'empty_title': 'ఇంకా ఏదీ లేదు',
    'following_empty': 'ఫాలోయింగ్‌లో, మీరు ఫాలో చేసే వ్యక్తుల కార్డులు మరియు మీరు సేవ్ చేసిన కార్డులు కనిపిస్తాయి. ప్రొఫైల్ చూడటానికి రచయితను నొక్కి ఫాలో చేయండి.',
    'browse_all': 'అన్ని వార్తలు చూడండి',
    'clear_goal_browse': 'లక్ష్యం క్లియర్ చేసి అన్నీ చూడండి',
    'cat_all': 'అన్ని వార్తలు',
    'cat_local': 'స్థానిక వార్తలు',
    'cat_stock': 'స్టాక్ మార్కెట్',
    'cat_sports': 'క్రీడలు',
    'cat_movies': 'సినిమాలు',
    'cat_tech': 'టెక్',
    'cat_following': 'ఫాలోయింగ్',
    'profile_title': 'ప్రొఫైల్',
    'citizen_reporter': 'పౌర విలేఖరి',
    'continue_google': 'Google తో కొనసాగించండి',
    'signed_in_google': 'Google తో సైన్ ఇన్ అయ్యారు',
    'sign_out': 'సైన్ అవుట్',
    'account': 'ఖాతా',
    'install_title': 'InstaNews యాప్ ఇన్స్టాల్ చేయండి',
    'install_sub': 'పూర్తి స్క్రీన్ అనుభవం కోసం InstaNews ని మీ హోమ్ స్క్రీన్‌కు జోడించండి.',
    'install_sub_alt': 'Chrome/Edge లో instanews.live తెరిచి, బ్రౌజర్ ఇన్స్టాల్ ఆప్షన్ వాడండి.',
    'installed_title': 'InstaNews ఇన్స్టాల్ అయింది',
    'installed_sub': 'మీరు ఇన్స్టాల్ చేసిన యాప్ వాడుతున్నారు. బ్రౌజర్ బార్లు లేవు — వార్తలు మాత్రమే.',
    'install_app': 'యాప్ ఇన్స్టాల్ చేయండి',
    'installed': 'ఇన్స్టాల్ అయింది',
    'invite_friends': 'స్నేహితులను ఆహ్వానించండి',
    'invite_sub': 'మీ స్నేహితులతో InstaNews షేర్ చేయండి.',
    'copy_invite_link': 'ఇన్వైట్ లింక్ కాపీ చేయండి',
    'invite_link_copied': 'ఇన్వైట్ లింక్ కాపీ అయింది',
    'liked': 'లైక్ చేసినవి',
    'saved': 'సేవ్ చేసినవి',
    'commented': 'వ్యాఖ్యానించినవి',
    'followers': 'ఫాలోవర్లు',
    'posts': 'పోస్టులు',
    'my_posts': 'నా పోస్టులు',
    'no_posts_yet': 'ఇంకా పోస్టులు లేవు — పోస్ట్ ట్యాబ్ నొక్కి మీ మొదటి వార్త ప్రచురించండి.',
    'views': 'వీక్షణలు',
    'likes': 'లైక్స్',
    'comments': 'వ్యాఖ్యలు',
    'shares': 'షేర్లు',
    'recently_viewed': 'ఇటీవల చూసినవి',
    'nothing_viewed': 'ఇంకా ఏదీ చూడలేదు — ఫీడ్ స్వైప్ చేయండి.',
    'your_activity': 'మీ కార్యకలాపం',
    'activity_sub': 'ఈ సెషన్‌లో మీ వీక్షణలు మరియు షేర్లు.',
    'viewed': 'చూసినవి',
    'shared': 'షేర్ చేసినవి',
    'messages_title': 'సందేశాలు',
    'tagline': 'చిన్న వార్తలు, సెకన్లలో స్వైప్ చేయండి',
    'photo_prefix': 'ఫోటో',
    'goal_suffix': 'లక్ష్యం',
    'welcome_title': 'InstaNews కు స్వాగతం',
    'post_news_title': 'వార్త పోస్ట్ చేయండి',
    'continue_guest': 'అతిథిగా కొనసాగండి',
    'where_title': 'మీరు ఎక్కడ ఉంటారు?',
    'where_sub':
        'మీ ప్రాంత వార్తలు ముందుగా వస్తాయి, యాప్ మీ భాషలోకి మారుతుంది.',
    'use_location': 'నా లొకేషన్ వాడండి',
    'choose_state': 'మీ రాష్ట్రం లేదా నగరం ఎంచుకోండి',
    'location_failed': 'మీ లొకేషన్ దొరకలేదు. కింద మీ రాష్ట్రాన్ని ఎంచుకోండి.',
    'location_private': 'మీ లొకేషన్ ఈ ఫోన్‌లోనే ఉంటుంది.',
    'language': 'భాష',
    'next': 'తర్వాత',
    'topics': 'అంశాలు',
    'topics_title': 'మీకు ఏ వార్తలు కావాలి?',
    'topics_sub': 'కనీసం ఒకటి ఎంచుకోండి. అవి మీ ఫీడ్‌లో ముందుగా వస్తాయి.',
    'start_reading': 'చదవడం ప్రారంభించండి',
    'search_place': 'రాష్ట్రం లేదా నగరం వెతకండి',
    'all_india': 'భారతదేశం అంతా',
    'cat_jobs': 'ఉద్యోగాలు',
    'job_role': 'ఉద్యోగం',
    'vacancies': 'ఖాళీలు',
    'eligibility': 'అర్హత',
    'start_date': 'ప్రారంభ తేదీ',
    'last_date': 'చివరి తేదీ',
    'fee': 'ఫీజు',
    'see_notice': 'అధికారిక నోటీసు చూడండి',
    'apply_now': 'దరఖాస్తు చేయండి',
    'official_site': 'అధికారిక వెబ్‌సైట్',
    'job_warning':
        'దరఖాస్తు చేసే ముందు లేదా ఫీజు చెల్లించే ముందు అధికారిక నోటీసు చూడండి.',
    'follow': 'ఫాలో',
    'notifications': 'నోటిఫికేషన్లు',
    'mark_all_read': 'అన్నీ చదివినట్లు గుర్తించు',
    'all_caught_up': 'కొత్తవి ఏమీ లేవు',
    'headline_hint': 'శీర్షిక',
    'story_hint': 'ఏం జరిగింది? ఎవరు, ఎక్కడ, ఎప్పుడు?',
    'add_photo': 'ఫోటో జోడించండి',
    'take_photo': 'ఫోటో తీయండి',
    'choose_photo': 'గ్యాలరీ నుండి ఎంచుకోండి',
    'add_location': 'ప్రదేశం జోడించండి',
    'post_note':
        'ప్రతి పోస్ట్‌ను చూసిన తర్వాతే “User Submitted” అని ఫీడ్‌లో చూపిస్తాం.',
    'post_done': 'పంపబడింది. ఆమోదం పొందాక ఫీడ్‌లో కనిపిస్తుంది.',
    'post_failed': 'ఇప్పుడు పోస్ట్ కాలేదు. కాసేపటి తర్వాత ప్రయత్నించండి; మీరు రాసినది ఇక్కడే ఉంది.',
    'photo_failed': 'ఫోటో అప్‌లోడ్ కాలేదు. మళ్ళీ ప్రయత్నించండి లేదా ఫోటో తీసేసి పోస్ట్ చేయండి.',
    'headline_empty': 'శీర్షిక రాయండి.',
    'headline_long': 'శీర్షిక 10 పదాలలోపు ఉండాలి.',
    'story_short': 'కనీసం 20 పదాలు రాయండి. దాదాపు 60 అయితే బాగుంటుంది.',
    'post_limit': 'ఈ రోజు 10 పోస్టుల పరిమితి అయిపోయింది. రేపు ప్రయత్నించండి.',
    'signin_post': 'వార్త పోస్ట్ చేయడానికి సైన్ ఇన్ అవ్వండి',
    'signin_chat': 'చాట్ చేయడానికి సైన్ ఇన్ అవ్వండి',
    'signin_chat_sub': 'మీ సందేశాలు ఇతర పాఠకులకు కనిపించవు.',
    'search_people': 'పేరు లేదా @username వెతకండి',
    'no_chats': 'ఇంకా చాట్‌లు లేవు. స్నేహితుని పేరు లేదా @username వెతకండి.',
    'suggested_people': 'మీకు సూచనలు',
    'suggested_reporters': 'ఫాలో చేయదగిన రిపోర్టర్లు',
    'sign_up': 'సైన్ అప్',
    'log_in': 'లాగిన్',
    'sign_up_or_log_in': 'సైన్ అప్ లేదా లాగిన్',
    'create_account': 'ఖాతా తెరవండి',
    'your_name': 'మీ పేరు',
    'password': 'పాస్‌వర్డ్',
    'have_account': 'ఖాతా ఉందా? లాగిన్ అవ్వండి',
    'new_here': 'కొత్తవారా? ఖాతా తెరవండి',
    'or': 'లేదా',
    'password_note': 'మేము ఈమెయిల్, ఫోన్ నంబర్ అడగము. కాబట్టి పాస్‌వర్డ్ మర్చిపోతే తిరిగి పొందలేరు. జాగ్రత్తగా ఉంచుకోండి.',
    'password_short': 'కనీసం 8 అక్షరాలు వాడండి.',
    'password_same': 'పాస్‌వర్డ్, యూజర్‌నేమ్ ఒకటే ఉండకూడదు.',
    'username_bad':
        '3 నుండి 20 ఇంగ్లీష్ అక్షరాలు లేదా అంకెలు వాడండి; మొదట అక్షరం ఉండాలి.',
    'username_refused': 'ఈ యూజర్‌నేమ్ అనుమతించబడదు. వేరేది ఎంచుకోండి.',
    'wrong_login': 'యూజర్‌నేమ్ లేదా పాస్‌వర్డ్ తప్పు.',
    'try_later': 'ఇప్పుడు కుదరలేదు. కాసేపటి తర్వాత ప్రయత్నించండి.',
    'start_title': 'మీ ఊరి వార్తలు, మీ భాషలో',
    'start_sub': 'క్రికెట్, ఉద్యోగాలు, సినిమా, మార్కెట్ వార్తలు 60 పదాల్లో.',
    'username_label': 'యూజర్‌నేమ్',
    'username_taken': 'ఈ యూజర్‌నేమ్ ఇప్పటికే ఉంది',
    'privacy': 'గోప్యత',
    'profile_picture': 'ప్రొఫైల్ ఫోటో',
    'own_photo': 'ఫోటో ఎంచుకోండి',
    'photo_needs_account': 'మీ సొంత ఫోటో పెట్టడానికి లాగిన్ అవ్వండి.',
    'picture_failed': 'ఫోటో సేవ్ కాలేదు. మళ్లీ ప్రయత్నించండి.',
    'report_post': 'ఈ పోస్ట్‌ను రిపోర్ట్ చేయండి',
    'report_comment': 'ఈ కామెంట్‌ను రిపోర్ట్ చేయండి',
    'report_false': 'తప్పుడు లేదా తప్పుదోవ పట్టించే సమాచారం',
    'report_photo': 'తప్పు ఫోటో',
    'report_abuse': 'ద్వేషం లేదా దూషణ',
    'report_adult': 'హింస లేదా అశ్లీలం',
    'report_spam': 'స్పామ్ లేదా ప్రకటన',
    'report_copyright': 'అనుమతి లేకుండా కాపీ చేసింది',
    'report_other': 'వేరే కారణం',
    'report_details': 'ఏమి తప్పుగా ఉంది?',
    'report_send': 'రిపోర్ట్ పంపండి',
    'report_thanks': 'ధన్యవాదాలు. మేము పరిశీలిస్తాం, ఇది మీకు మళ్లీ కనిపించదు.',
    'edit_comment': 'కామెంట్ మార్చండి',
    'delete_comment': 'కామెంట్ తొలగించండి',
    'delete_post': 'ఈ పోస్ట్‌ను తొలగించాలా?',
    'delete_post_note': 'ఇది కామెంట్లతో సహా అందరికీ తొలగిపోతుంది.',
    'post_deleted': 'మీ పోస్ట్ తొలగించబడింది.',
    'edited': 'మార్చబడింది',
    'delete': 'తొలగించండి',
    'cancel': 'వద్దు',
    'save': 'సేవ్ చేయండి',
    'ok': 'సరే',
    'share': 'షేర్ చేయండి',
  },
  'hi': {
    'read_source': 'पूरी खबर पढ़ें',
    'save_action': 'सेव',
    'nav_news': 'समाचार',
    'nav_chats': 'चैट',
    'nav_post': 'पोस्ट',
    'nav_saved': 'सहेजे गए',
    'nav_me': 'मैं',
    'search_news': 'समाचार खोजें',
    'search_topics_sub': 'विषय, लोग, जगहें',
    'search_label': 'खोजें',
    'search_hint': 'विषय, कीवर्ड या @हैंडल',
    'search_empty_hint': 'विषय, कीवर्ड, जगह या @हैंडल से खोजें।',
    'nothing_found': '"{q}" के लिए कुछ नहीं मिला',
    'categories': 'श्रेणियाँ',
    'your_goal': 'आपका लक्ष्य',
    'goal_question': 'आप क्या बनना चाहते हैं?',
    'goal_desc': 'लक्ष्य तय करें और आपका फ़ीड मेल खाते समाचारों, प्रेरणा और असली कहानियों पर केंद्रित होगा।',
    'goal_hint': 'उदा. मैं क्रिकेटर बनना चाहता हूँ',
    'set_my_goal': 'मेरा लक्ष्य तय करें',
    'reset_algorithm': 'एल्गोरिथ्म रीसेट करें',
    'your_interests': 'रुचियाँ',
    'goal_filtered_note':
        'फ़ीड केवल इन्हीं रुचियों तक सीमित है — कोई अन्य भटकाव नहीं।',
    'goal_set_msg': 'लक्ष्य तय हो गया — फ़ीड आपकी रुचियों के अनुसार फ़िल्टर है। साफ़ करने के लिए कभी भी रीसेट करें।',
    'no_match_msg': '"{prompt}" से मेल खाती कोई कहानी अभी नहीं है — नवीनतम समाचार दिखा रहे हैं। प्रकाशित होते ही मेल खाती कहानियाँ यहाँ दिखेंगी।',
    'algorithm_reset_msg': 'एल्गोरिथ्म रीसेट — सामान्य फ़ीड पर वापस।',
    'empty_title': 'यहाँ अभी कुछ नहीं',
    'following_empty': 'फ़ॉलोइंग में, आपको फ़ॉलो किए गए लोगों के कार्ड और आपके सहेजे गए कार्ड दिखेंगे। लेखक की प्रोफ़ाइल देखने और फ़ॉलो करने के लिए उन पर टैप करें।',
    'browse_all': 'सभी समाचार देखें',
    'clear_goal_browse': 'लक्ष्य साफ़ करें और सब देखें',
    'cat_all': 'सभी समाचार',
    'cat_local': 'स्थानीय समाचार',
    'cat_stock': 'शेयर बाज़ार',
    'cat_sports': 'खेल',
    'cat_movies': 'फ़िल्में',
    'cat_tech': 'तकनीक',
    'cat_following': 'फ़ॉलोइंग',
    'profile_title': 'प्रोफ़ाइल',
    'citizen_reporter': 'नागरिक पत्रकार',
    'continue_google': 'Google के साथ जारी रखें',
    'signed_in_google': 'Google से साइन इन किया',
    'sign_out': 'साइन आउट',
    'account': 'खाता',
    'install_title': 'InstaNews ऐप इंस्टॉल करें',
    'install_sub':
        'पूर्ण-स्क्रीन अनुभव के लिए InstaNews को अपनी होम स्क्रीन पर जोड़ें।',
    'install_sub_alt': 'Chrome/Edge में instanews.live खोलें, फिर ब्राउज़र का इंस्टॉल विकल्प उपयोग करें।',
    'installed_title': 'InstaNews इंस्टॉल है',
    'installed_sub': 'आप इंस्टॉल किया गया ऐप उपयोग कर रहे हैं। कोई ब्राउज़र बार नहीं — सिर्फ़ समाचार।',
    'install_app': 'ऐप इंस्टॉल करें',
    'installed': 'इंस्टॉल है',
    'invite_friends': 'दोस्तों को आमंत्रित करें',
    'invite_sub': 'अपने दोस्तों के साथ InstaNews शेयर करें।',
    'copy_invite_link': 'आमंत्रण लिंक कॉपी करें',
    'invite_link_copied': 'आमंत्रण लिंक कॉपी हुआ',
    'liked': 'पसंद किए गए',
    'saved': 'सहेजे गए',
    'commented': 'टिप्पणी किए गए',
    'followers': 'फ़ॉलोअर्स',
    'posts': 'पोस्ट',
    'my_posts': 'मेरी पोस्ट',
    'no_posts_yet':
        'अभी कोई पोस्ट नहीं — पोस्ट टैब टैप करके अपनी पहली ख़बर प्रकाशित करें।',
    'views': 'दृश्य',
    'likes': 'लाइक्स',
    'comments': 'टिप्पणियाँ',
    'shares': 'शेयर',
    'recently_viewed': 'हाल ही में देखे गए',
    'nothing_viewed': 'अभी कुछ नहीं देखा — फ़ीड स्वाइप करें।',
    'your_activity': 'आपकी गतिविधि',
    'activity_sub': 'इस सत्र में आपके दृश्य और शेयर।',
    'viewed': 'देखे गए',
    'shared': 'शेयर किए गए',
    'messages_title': 'संदेश',
    'tagline': 'छोटी ख़बरें, सेकंडों में स्वाइप करें',
    'photo_prefix': 'फ़ोटो',
    'goal_suffix': 'लक्ष्य',
    'welcome_title': 'InstaNews में आपका स्वागत है',
    'post_news_title': 'समाचार पोस्ट करें',
    'continue_guest': 'अतिथि के रूप में जारी रखें',
    'where_title': 'आप कहाँ रहते हैं?',
    'where_sub':
        'आपके इलाके की खबरें पहले आएँगी और ऐप आपकी भाषा में बदल जाएगा।',
    'use_location': 'मेरी लोकेशन इस्तेमाल करें',
    'choose_state': 'अपना राज्य या शहर चुनें',
    'location_failed': 'आपकी लोकेशन नहीं मिली। नीचे अपना राज्य चुनें।',
    'location_private': 'आपकी लोकेशन इसी फ़ोन में रहती है।',
    'language': 'भाषा',
    'next': 'आगे',
    'topics': 'विषय',
    'topics_title': 'आप क्या पढ़ना चाहते हैं?',
    'topics_sub': 'कम से कम एक चुनें। ये आपके फ़ीड में पहले आएँगे।',
    'start_reading': 'पढ़ना शुरू करें',
    'search_place': 'राज्य या शहर खोजें',
    'all_india': 'पूरा भारत',
    'cat_jobs': 'नौकरियाँ',
    'job_role': 'पद',
    'vacancies': 'रिक्तियाँ',
    'eligibility': 'योग्यता',
    'start_date': 'शुरू की तारीख',
    'last_date': 'अंतिम तारीख',
    'fee': 'शुल्क',
    'see_notice': 'आधिकारिक सूचना देखें',
    'apply_now': 'आवेदन करें',
    'official_site': 'आधिकारिक वेबसाइट',
    'job_warning': 'आवेदन करने या शुल्क देने से पहले आधिकारिक सूचना देख लें।',
    'follow': 'फ़ॉलो करें',
    'notifications': 'सूचनाएँ',
    'mark_all_read': 'सभी पढ़ा हुआ करें',
    'all_caught_up': 'कोई नई सूचना नहीं',
    'headline_hint': 'शीर्षक',
    'story_hint': 'क्या हुआ? कौन, कहाँ और कब?',
    'add_photo': 'फ़ोटो जोड़ें',
    'take_photo': 'फ़ोटो लें',
    'choose_photo': 'गैलरी से चुनें',
    'add_location': 'जगह जोड़ें',
    'post_note':
        'हर पोस्ट जाँच के बाद ही “User Submitted” के साथ फ़ीड में दिखती है।',
    'post_done': 'भेज दिया गया। मंज़ूरी के बाद फ़ीड में दिखेगा।',
    'post_failed':
        'अभी पोस्ट नहीं हो सका। थोड़ी देर बाद कोशिश करें; आपका लिखा यहीं है।',
    'photo_failed':
        'फ़ोटो अपलोड नहीं हुई। फिर कोशिश करें या उसे हटाकर पोस्ट करें।',
    'headline_empty': 'शीर्षक लिखें।',
    'headline_long': 'शीर्षक 10 शब्दों तक रखें।',
    'story_short': 'कम से कम 20 शब्द लिखें। लगभग 60 सबसे अच्छे हैं।',
    'post_limit': 'आज की 10 पोस्ट की सीमा पूरी हो गई। कल कोशिश करें।',
    'signin_post': 'खबर पोस्ट करने के लिए साइन इन करें',
    'signin_chat': 'चैट करने के लिए साइन इन करें',
    'signin_chat_sub': 'दूसरे पाठक आपके संदेश नहीं देख सकते।',
    'search_people': 'नाम या @username खोजें',
    'no_chats': 'अभी कोई चैट नहीं। दोस्त का नाम या @username खोजें।',
    'suggested_people': 'सुझाए गए लोग',
    'suggested_reporters': 'फ़ॉलो करने लायक रिपोर्टर',
    'sign_up': 'साइन अप',
    'log_in': 'लॉग इन',
    'sign_up_or_log_in': 'साइन अप या लॉग इन',
    'create_account': 'खाता बनाएँ',
    'your_name': 'आपका नाम',
    'password': 'पासवर्ड',
    'have_account': 'खाता है? लॉग इन करें',
    'new_here': 'नए हैं? खाता बनाएँ',
    'or': 'या',
    'password_note': 'हम ईमेल या फ़ोन नंबर नहीं माँगते, इसलिए भूला हुआ पासवर्ड वापस नहीं मिल सकता। इसे सँभालकर रखें।',
    'password_short': 'कम से कम 8 अक्षर रखें।',
    'password_same': 'पासवर्ड और यूज़रनेम अलग होने चाहिए।',
    'username_bad': '3 से 20 अंग्रेज़ी अक्षर या अंक रखें; शुरुआत अक्षर से हो।',
    'username_refused': 'यह यूज़रनेम मान्य नहीं है। दूसरा चुनें।',
    'wrong_login': 'यूज़रनेम या पासवर्ड गलत है।',
    'try_later': 'अभी नहीं हो सका। थोड़ी देर बाद कोशिश करें।',
    'start_title': 'आपके शहर की खबरें, आपकी भाषा में',
    'start_sub':
        'क्रिकेट, नौकरियाँ, सिनेमा, बाज़ार और बहुत कुछ, 60 शब्दों में।',
    'username_label': 'यूज़रनेम',
    'username_taken': 'यह यूज़रनेम पहले से लिया हुआ है',
    'privacy': 'गोपनीयता',
    'profile_picture': 'प्रोफ़ाइल फ़ोटो',
    'own_photo': 'फ़ोटो चुनें',
    'photo_needs_account': 'अपनी फ़ोटो लगाने के लिए लॉग इन करें।',
    'picture_failed': 'फ़ोटो सेव नहीं हुई। फिर से कोशिश करें।',
    'report_post': 'इस पोस्ट की रिपोर्ट करें',
    'report_comment': 'इस टिप्पणी की रिपोर्ट करें',
    'report_false': 'झूठी या भ्रामक जानकारी',
    'report_photo': 'गलत फ़ोटो',
    'report_abuse': 'नफ़रत या गाली-गलौज',
    'report_adult': 'हिंसक या अश्लील',
    'report_spam': 'स्पैम या विज्ञापन',
    'report_copyright': 'बिना अनुमति कॉपी किया गया',
    'report_other': 'कोई और कारण',
    'report_details': 'क्या गलत है?',
    'report_send': 'रिपोर्ट भेजें',
    'report_thanks':
        'धन्यवाद। हम इसकी जाँच करेंगे, और यह आपको फिर नहीं दिखेगा।',
    'edit_comment': 'टिप्पणी बदलें',
    'delete_comment': 'टिप्पणी हटाएँ',
    'delete_post': 'यह पोस्ट हटाएँ?',
    'delete_post_note': 'यह टिप्पणियों सहित सबके लिए हट जाएगी।',
    'post_deleted': 'आपकी पोस्ट हटा दी गई।',
    'edited': 'बदला गया',
    'delete': 'हटाएँ',
    'cancel': 'रद्द करें',
    'save': 'सेव करें',
    'ok': 'ठीक है',
    'share': 'शेयर करें',
  },
  'ta': {
    'read_source': 'முழு செய்தி',
    'save_action': 'சேமி',
    'nav_news': 'செய்திகள்',
    'nav_chats': 'அரட்டை',
    'nav_post': 'இடுகை',
    'nav_saved': 'சேமித்தவை',
    'nav_me': 'நான்',
    'search_news': 'செய்திகளைத் தேடுங்கள்',
    'search_topics_sub': 'தலைப்புகள், நபர்கள், இடங்கள்',
    'search_label': 'தேடு',
    'search_hint': 'தலைப்பு, முக்கியச்சொல் அல்லது @கைப்பிடி',
    'search_empty_hint':
        'தலைப்பு, முக்கியச்சொல், இடம் அல்லது @கைப்பிடி மூலம் தேடவும்.',
    'nothing_found': '"{q}" க்கு எதுவும் கிடைக்கவில்லை',
    'categories': 'பிரிவுகள்',
    'your_goal': 'உங்கள் இலக்கு',
    'goal_question': 'நீங்கள் என்னவாக விரும்புகிறீர்கள்?',
    'goal_desc': 'இலக்கை அமைக்கவும், உங்கள் ஊட்டம் பொருந்தும் செய்திகள், ஊக்கம் மற்றும் உண்மையான பயணங்களில் கவனம் செலுத்தும்.',
    'goal_hint': 'எ.கா. நான் ஒரு கிரிக்கெட் வீரராக விரும்புகிறேன்',
    'set_my_goal': 'என் இலக்கை அமைக்கவும்',
    'reset_algorithm': 'வழிமுறையை மீட்டமைக்கவும்',
    'your_interests': 'ஆர்வங்கள்',
    'goal_filtered_note': 'ஊட்டம் இந்த ஆர்வங்களுக்கு மட்டுமே வடிகட்டப்பட்டது — வேறு கவனச்சிதறல்கள் இல்லை.',
    'goal_set_msg': 'இலக்கு அமைக்கப்பட்டது — ஊட்டம் உங்கள் ஆர்வங்களுக்கு வடிகட்டப்பட்டது. எப்போது வேண்டுமானாலும் மீட்டமைப்பைப் பயன்படுத்தவும்.',
    'no_match_msg': '"{prompt}" உடன் பொருந்தும் செய்திகள் இன்னும் இல்லை — சமீபத்திய செய்திகளைக் காட்டுகிறோம். பொருந்தும் செய்திகள் வெளியிடப்பட்டதும் இங்கே தோன்றும்.',
    'algorithm_reset_msg':
        'வழிமுறை மீட்டமைக்கப்பட்டது — வழக்கமான ஊட்டத்திற்குத் திரும்பவும்.',
    'empty_title': 'இங்கே இன்னும் எதுவும் இல்லை',
    'following_empty': 'பின்தொடர்தலில், நீங்கள் பின்தொடரும் நபர்களின் அட்டைகளும் நீங்கள் சேமித்த அட்டைகளும் தெரியும். சுயவிவரத்தைப் பார்க்கவும் பின்தொடரவும் ஆசிரியரைத் தட்டவும்.',
    'browse_all': 'அனைத்துச் செய்திகளையும் பார்க்கவும்',
    'clear_goal_browse': 'இலக்கை அழித்து அனைத்தையும் பார்க்கவும்',
    'cat_all': 'அனைத்துச் செய்திகள்',
    'cat_local': 'உள்ளூர் செய்திகள்',
    'cat_stock': 'பங்குச் சந்தை',
    'cat_sports': 'விளையாட்டு',
    'cat_movies': 'திரைப்படங்கள்',
    'cat_tech': 'தொழில்நுட்பம்',
    'cat_following': 'பின்தொடர்கிறவை',
    'profile_title': 'சுயவிவரம்',
    'citizen_reporter': 'குடிமகன் நிருபர்',
    'continue_google': 'Google உடன் தொடரவும்',
    'signed_in_google': 'Google மூலம் உள்நுழைந்துள்ளீர்கள்',
    'sign_out': 'வெளியேறு',
    'account': 'கணக்கு',
    'install_title': 'InstaNews பயன்பாட்டை நிறுவவும்',
    'install_sub': 'முழுத்திரை அனுபவத்திற்கு InstaNews ஐ உங்கள் முகப்புத் திரையில் சேர்க்கவும்.',
    'install_sub_alt': 'Chrome/Edge இல் instanews.live ஐத் திறந்து, உலாவியின் நிறுவல் விருப்பத்தைப் பயன்படுத்தவும்.',
    'installed_title': 'InstaNews நிறுவப்பட்டுள்ளது',
    'installed_sub': 'நீங்கள் நிறுவப்பட்ட பயன்பாட்டைப் பயன்படுத்துகிறீர்கள். உலாவி பட்டைகள் இல்லை — செய்திகள் மட்டும்.',
    'install_app': 'பயன்பாட்டை நிறுவவும்',
    'installed': 'நிறுவப்பட்டது',
    'invite_friends': 'நண்பர்களை அழைக்கவும்',
    'invite_sub': 'உங்கள் நண்பர்களுடன் InstaNews ஐப் பகிரவும்.',
    'copy_invite_link': 'அழைப்பு இணைப்பை நகலெடுக்கவும்',
    'invite_link_copied': 'அழைப்பு இணைப்பு நகலெடுக்கப்பட்டது',
    'liked': 'விரும்பியவை',
    'saved': 'சேமித்தவை',
    'commented': 'கருத்திட்டவை',
    'followers': 'பின்தொடர்பவர்கள்',
    'posts': 'இடுகைகள்',
    'my_posts': 'என் இடுகைகள்',
    'no_posts_yet': 'இன்னும் இடுகைகள் இல்லை — இடுகை தாவலைத் தட்டி உங்கள் முதல் செய்தியை வெளியிடவும்.',
    'views': 'காட்சிகள்',
    'likes': 'விருப்பங்கள்',
    'comments': 'கருத்துகள்',
    'shares': 'பகிர்வுகள்',
    'recently_viewed': 'சமீபத்தில் பார்த்தவை',
    'nothing_viewed':
        'இன்னும் எதுவும் பார்க்கவில்லை — ஊட்டத்தை ஸ்வைப் செய்யவும்.',
    'your_activity': 'உங்கள் செயல்பாடு',
    'activity_sub': 'இந்த அமர்வில் உங்கள் பார்வைகள் மற்றும் பகிர்வுகள்.',
    'viewed': 'பார்த்தவை',
    'shared': 'பகிர்ந்தவை',
    'messages_title': 'செய்திகள்',
    'tagline': 'குறுகிய செய்திகள், வினாடிகளில் ஸ்வைப் செய்யவும்',
    'photo_prefix': 'புகைப்படம்',
    'goal_suffix': 'இலக்கு',
    'welcome_title': 'InstaNews க்கு வருக',
    'post_news_title': 'செய்தியை இடுகையிடவும்',
    'continue_guest': 'விருந்தினராகத் தொடரவும்',
    'where_title': 'நீங்கள் எங்கு வசிக்கிறீர்கள்?',
    'where_sub':
        'உங்கள் பகுதிச் செய்திகள் முதலில் வரும், ஆப் உங்கள் மொழிக்கு மாறும்.',
    'use_location': 'என் இருப்பிடம்',
    'choose_state': 'உங்கள் மாநிலம் அல்லது நகரத்தைத் தேர்வுசெய்யவும்',
    'location_failed':
        'இருப்பிடம் கிடைக்கவில்லை. கீழே உங்கள் மாநிலத்தைத் தேர்வுசெய்யவும்.',
    'location_private': 'உங்கள் இருப்பிடம் இந்த ஃபோனிலேயே இருக்கும்.',
    'language': 'மொழி',
    'next': 'அடுத்து',
    'topics': 'தலைப்புகள்',
    'topics_title': 'நீங்கள் என்ன படிக்க விரும்புகிறீர்கள்?',
    'topics_sub':
        'குறைந்தது ஒன்றைத் தேர்வுசெய்யவும். இவை உங்கள் ஃபீடில் முதலில் வரும்.',
    'start_reading': 'படிக்கத் தொடங்கு',
    'search_place': 'மாநிலம் அல்லது நகரத்தைத் தேடு',
    'all_india': 'இந்தியா முழுவதும்',
    'cat_jobs': 'வேலைவாய்ப்பு',
    'job_role': 'பணி',
    'vacancies': 'காலியிடங்கள்',
    'eligibility': 'தகுதி',
    'start_date': 'தொடக்க தேதி',
    'last_date': 'கடைசி தேதி',
    'fee': 'கட்டணம்',
    'see_notice': 'அதிகாரப்பூர்வ அறிவிப்பைப் பார்க்கவும்',
    'apply_now': 'விண்ணப்பிக்கவும்',
    'official_site': 'அதிகாரப்பூர்வ தளம்',
    'job_warning': 'விண்ணப்பிக்கும் அல்லது கட்டணம் செலுத்தும் முன் அதிகாரப்பூர்வ அறிவிப்பைப் பார்க்கவும்.',
    'follow': 'பின்தொடர்',
    'notifications': 'அறிவிப்புகள்',
    'mark_all_read': 'எல்லாம் படித்ததாகக் குறி',
    'all_caught_up': 'புதிய அறிவிப்புகள் இல்லை',
    'headline_hint': 'தலைப்பு',
    'story_hint': 'என்ன நடந்தது? யார், எங்கே, எப்போது?',
    'add_photo': 'புகைப்படம் சேர்',
    'take_photo': 'புகைப்படம் எடு',
    'choose_photo': 'கேலரியிலிருந்து தேர்வுசெய்',
    'add_location': 'இடத்தைச் சேர்',
    'post_note': 'ஒவ்வொரு பதிவும் சரிபார்த்த பிறகே “User Submitted” என ஃபீடில் தோன்றும்.',
    'post_done': 'அனுப்பப்பட்டது. ஒப்புதல் கிடைத்ததும் ஃபீடில் தோன்றும்.',
    'post_failed': 'இப்போது பதிவிட முடியவில்லை. பிறகு முயலவும்; நீங்கள் எழுதியது இங்கேயே உள்ளது.',
    'photo_failed': 'புகைப்படம் பதிவேறவில்லை. மீண்டும் முயலவும் அல்லது அதை நீக்கிவிட்டுப் பதிவிடவும்.',
    'headline_empty': 'தலைப்பை எழுதவும்.',
    'headline_long': 'தலைப்பு 10 சொற்களுக்குள் இருக்கட்டும்.',
    'story_short': 'குறைந்தது 20 சொற்கள் எழுதவும். சுமார் 60 சிறந்தது.',
    'post_limit': 'இன்றைய 10 பதிவுகளின் வரம்பு முடிந்தது. நாளை முயலவும்.',
    'signin_post': 'செய்தி பதிவிட உள்நுழையவும்',
    'signin_chat': 'அரட்டைக்கு உள்நுழையவும்',
    'signin_chat_sub': 'மற்ற வாசகர்கள் உங்கள் செய்திகளைப் பார்க்க முடியாது.',
    'search_people': 'பெயர் அல்லது @username தேடு',
    'no_chats':
        'இன்னும் அரட்டைகள் இல்லை. நண்பரின் பெயர் அல்லது @username தேடவும்.',
    'suggested_people': 'பரிந்துரைக்கப்பட்டவர்கள்',
    'suggested_reporters': 'பின்தொடர நிருபர்கள்',
    'sign_up': 'பதிவு செய்',
    'log_in': 'உள்நுழை',
    'sign_up_or_log_in': 'பதிவு அல்லது உள்நுழைவு',
    'create_account': 'கணக்கு உருவாக்கு',
    'your_name': 'உங்கள் பெயர்',
    'password': 'கடவுச்சொல்',
    'have_account': 'கணக்கு உள்ளதா? உள்நுழையவும்',
    'new_here': 'புதியவரா? கணக்கு உருவாக்கவும்',
    'or': 'அல்லது',
    'password_note': 'மின்னஞ்சல், தொலைபேசி எண் கேட்பதில்லை; எனவே மறந்த கடவுச்சொல்லை மீட்க முடியாது. பத்திரமாக வைத்திருக்கவும்.',
    'password_short': 'குறைந்தது 8 எழுத்துகள் பயன்படுத்தவும்.',
    'password_same': 'கடவுச்சொல் பயனர்பெயரிலிருந்து வேறாக இருக்க வேண்டும்.',
    'username_bad': '3 முதல் 20 ஆங்கில எழுத்துகள் அல்லது எண்கள்; முதலில் எழுத்து இருக்க வேண்டும்.',
    'username_refused':
        'இந்தப் பயனர்பெயர் அனுமதிக்கப்படாது. வேறொன்றைத் தேர்வுசெய்யவும்.',
    'wrong_login': 'பயனர்பெயர் அல்லது கடவுச்சொல் தவறு.',
    'try_later': 'இப்போது முடியவில்லை. பிறகு முயலவும்.',
    'start_title': 'உங்கள் ஊர் செய்திகள், உங்கள் மொழியில்',
    'start_sub': 'கிரிக்கெட், வேலை, சினிமா, சந்தைச் செய்திகள் 60 சொற்களில்.',
    'username_label': 'பயனர்பெயர்',
    'username_taken': 'இந்தப் பயனர்பெயர் ஏற்கனவே உள்ளது',
    'privacy': 'தனியுரிமை',
    'profile_picture': 'சுயவிவரப் படம்',
    'own_photo': 'படத்தைத் தேர்வுசெய்யவும்',
    'photo_needs_account': 'உங்கள் சொந்தப் படத்தை வைக்க உள்நுழையவும்.',
    'picture_failed': 'படத்தைச் சேமிக்க முடியவில்லை. மீண்டும் முயலவும்.',
    'report_post': 'இந்தப் பதிவைப் புகாரளி',
    'report_comment': 'இந்தக் கருத்தைப் புகாரளி',
    'report_false': 'தவறான தகவல்',
    'report_photo': 'தவறான படம்',
    'report_abuse': 'வெறுப்பு அல்லது வசை',
    'report_adult': 'வன்முறை அல்லது ஆபாசம்',
    'report_spam': 'ஸ்பேம் அல்லது விளம்பரம்',
    'report_copyright': 'அனுமதியின்றி நகலெடுக்கப்பட்டது',
    'report_other': 'வேறு காரணம்',
    'report_details': 'என்ன தவறு?',
    'report_send': 'புகாரை அனுப்பு',
    'report_thanks':
        'நன்றி. நாங்கள் சரிபார்ப்போம், இது உங்களுக்கு மீண்டும் காட்டப்படாது.',
    'edit_comment': 'கருத்தைத் திருத்து',
    'delete_comment': 'கருத்தை நீக்கு',
    'delete_post': 'இந்தப் பதிவை நீக்கவா?',
    'delete_post_note': 'கருத்துகளுடன் அனைவருக்கும் நீக்கப்படும்.',
    'post_deleted': 'உங்கள் பதிவு நீக்கப்பட்டது.',
    'edited': 'திருத்தப்பட்டது',
    'delete': 'நீக்கு',
    'cancel': 'ரத்துசெய்',
    'save': 'சேமி',
    'ok': 'சரி',
    'share': 'பகிர்',
  },
  'kn': {
    'read_source': 'ಪೂರ್ಣ ಸುದ್ದಿ',
    'save_action': 'ಉಳಿಸಿ',
    'nav_news': 'ಸುದ್ದಿಗಳು',
    'nav_chats': 'ಚಾಟ್‌ಗಳು',
    'nav_post': 'ಪೋಸ್ಟ್',
    'nav_saved': 'ಉಳಿಸಿದವು',
    'nav_me': 'ನಾನು',
    'search_news': 'ಸುದ್ದಿ ಹುಡುಕಿ',
    'search_topics_sub': 'ವಿಷಯಗಳು, ಜನರು, ಸ್ಥಳಗಳು',
    'search_label': 'ಹುಡುಕಿ',
    'search_hint': 'ವಿಷಯ, ಕೀವರ್ಡ್ ಅಥವಾ @ಹ್ಯಾಂಡಲ್',
    'search_empty_hint': 'ವಿಷಯ, ಕೀವರ್ಡ್, ಸ್ಥಳ ಅಥವಾ @ಹ್ಯಾಂಡಲ್‌ನಿಂದ ಹುಡುಕಿ.',
    'nothing_found': '"{q}" ಗೆ ಏನೂ ಸಿಗಲಿಲ್ಲ',
    'categories': 'ವರ್ಗಗಳು',
    'your_goal': 'ನಿಮ್ಮ ಗುರಿ',
    'goal_question': 'ನೀವು ಏನಾಗಲು ಬಯಸುತ್ತೀರಿ?',
    'goal_desc': 'ಗುರಿ ಹೊಂದಿಸಿ, ನಿಮ್ಮ ಫೀಡ್ ಹೊಂದಾಣಿಕೆಯ ಸುದ್ದಿಗಳು, ಪ್ರೇರಣೆ ಮತ್ತು ನೈಜ ಪ್ರಯಾಣಗಳ ಮೇಲೆ ಕೇಂದ್ರೀಕರಿಸುತ್ತದೆ.',
    'goal_hint': 'ಉದಾ. ನಾನು ಕ್ರಿಕೆಟಿಗನಾಗಲು ಬಯಸುತ್ತೇನೆ',
    'set_my_goal': 'ನನ್ನ ಗುರಿ ಹೊಂದಿಸಿ',
    'reset_algorithm': 'ಅಲ್ಗಾರಿದಮ್ ಮರುಹೊಂದಿಸಿ',
    'your_interests': 'ಆಸಕ್ತಿಗಳು',
    'goal_filtered_note':
        'ಫೀಡ್ ಈ ಆಸಕ್ತಿಗಳಿಗೆ ಮಾತ್ರ ಸೀಮಿತವಾಗಿದೆ — ಬೇರೆ ಗಮನಭಂಗವಿಲ್ಲ.',
    'goal_set_msg': 'ಗುರಿ ಹೊಂದಿಸಲಾಗಿದೆ — ಫೀಡ್ ನಿಮ್ಮ ಆಸಕ್ತಿಗಳಿಗೆ ಫಿಲ್ಟರ್ ಆಗಿದೆ. ಯಾವಾಗ ಬೇಕಾದರೂ ಮರುಹೊಂದಿಸಿ ತೆರವುಗೊಳಿಸಿ.',
    'no_match_msg': '"{prompt}" ಗೆ ಹೊಂದುವ ಸುದ್ದಿಗಳು ಇನ್ನೂ ಇಲ್ಲ — ಇತ್ತೀಚಿನ ಸುದ್ದಿಗಳನ್ನು ತೋರಿಸುತ್ತಿದ್ದೇವೆ. ಹೊಂದುವ ಸುದ್ದಿಗಳು ಪ್ರಕಟವಾದಾಗ ಇಲ್ಲಿ ಕಾಣುತ್ತವೆ.',
    'algorithm_reset_msg':
        'ಅಲ್ಗಾರಿದಮ್ ಮರುಹೊಂದಿಸಲಾಗಿದೆ — ಸಾಮಾನ್ಯ ಫೀಡ್‌ಗೆ ಹಿಂತಿರುಗಿ.',
    'empty_title': 'ಇಲ್ಲಿ ಇನ್ನೂ ಏನೂ ಇಲ್ಲ',
    'following_empty': 'ಫಾಲೋಯಿಂಗ್‌ನಲ್ಲಿ, ನೀವು ಅನುಸರಿಸುವ ಜನರ ಕಾರ್ಡ್‌ಗಳು ಮತ್ತು ನೀವು ಉಳಿಸಿದ ಕಾರ್ಡ್‌ಗಳು ಕಾಣುತ್ತವೆ. ಪ್ರೊಫೈಲ್ ನೋಡಲು ಮತ್ತು ಅನುಸರಿಸಲು ಲೇಖಕರನ್ನು ಟ್ಯಾಪ್ ಮಾಡಿ.',
    'browse_all': 'ಎಲ್ಲಾ ಸುದ್ದಿಗಳನ್ನು ನೋಡಿ',
    'clear_goal_browse': 'ಗುರಿ ತೆರವುಗೊಳಿಸಿ ಎಲ್ಲವನ್ನೂ ನೋಡಿ',
    'cat_all': 'ಎಲ್ಲಾ ಸುದ್ದಿಗಳು',
    'cat_local': 'ಸ್ಥಳೀಯ ಸುದ್ದಿಗಳು',
    'cat_stock': 'ಷೇರು ಮಾರುಕಟ್ಟೆ',
    'cat_sports': 'ಕ್ರೀಡೆ',
    'cat_movies': 'ಚಲನಚಿತ್ರಗಳು',
    'cat_tech': 'ತಂತ್ರಜ್ಞಾನ',
    'cat_following': 'ಫಾಲೋಯಿಂಗ್',
    'profile_title': 'ಪ್ರೊಫೈಲ್',
    'citizen_reporter': 'ನಾಗರಿಕ ವರದಿಗಾರ',
    'continue_google': 'Google ನೊಂದಿಗೆ ಮುಂದುವರಿಯಿರಿ',
    'signed_in_google': 'Google ನೊಂದಿಗೆ ಸೈನ್ ಇನ್ ಆಗಿದೆ',
    'sign_out': 'ಸೈನ್ ಔಟ್',
    'account': 'ಖಾತೆ',
    'install_title': 'InstaNews ಅಪ್ಲಿಕೇಶನ್ ಸ್ಥಾಪಿಸಿ',
    'install_sub':
        'ಪೂರ್ಣ ಪರದೆಯ ಅನುಭವಕ್ಕಾಗಿ InstaNews ಅನ್ನು ನಿಮ್ಮ ಮುಖಪುಟಕ್ಕೆ ಸೇರಿಸಿ.',
    'install_sub_alt':
        'Chrome/Edge ನಲ್ಲಿ instanews.live ತೆರೆದು, ಬ್ರೌಸರ್ ಸ್ಥಾಪನೆ ಆಯ್ಕೆ ಬಳಸಿ.',
    'installed_title': 'InstaNews ಸ್ಥಾಪನೆಯಾಗಿದೆ',
    'installed_sub': 'ನೀವು ಸ್ಥಾಪಿಸಿದ ಅಪ್ಲಿಕೇಶನ್ ಬಳಸುತ್ತಿದ್ದೀರಿ. ಬ್ರೌಸರ್ ಬಾರ್‌ಗಳಿಲ್ಲ — ಸುದ್ದಿ ಮಾತ್ರ.',
    'install_app': 'ಅಪ್ಲಿಕೇಶನ್ ಸ್ಥಾಪಿಸಿ',
    'installed': 'ಸ್ಥಾಪಿಸಲಾಗಿದೆ',
    'invite_friends': 'ಸ್ನೇಹಿತರನ್ನು ಆಹ್ವಾನಿಸಿ',
    'invite_sub': 'ನಿಮ್ಮ ಸ್ನೇಹಿತರೊಂದಿಗೆ InstaNews ಹಂಚಿಕೊಳ್ಳಿ.',
    'copy_invite_link': 'ಆಹ್ವಾನ ಲಿಂಕ್ ನಕಲಿಸಿ',
    'invite_link_copied': 'ಆಹ್ವಾನ ಲಿಂಕ್ ನಕಲಿಸಲಾಗಿದೆ',
    'liked': 'ಇಷ್ಟಪಟ್ಟವು',
    'saved': 'ಉಳಿಸಿದವು',
    'commented': 'ಪ್ರತಿಕ್ರಿಯಿಸಿದವು',
    'followers': 'ಅನುಯಾಯಿಗಳು',
    'posts': 'ಪೋಸ್ಟ್‌ಗಳು',
    'my_posts': 'ನನ್ನ ಪೋಸ್ಟ್‌ಗಳು',
    'no_posts_yet': 'ಇನ್ನೂ ಪೋಸ್ಟ್‌ಗಳಿಲ್ಲ — ಪೋಸ್ಟ್ ಟ್ಯಾಬ್ ಟ್ಯಾಪ್ ಮಾಡಿ ನಿಮ್ಮ ಮೊದಲ ಸುದ್ದಿ ಪ್ರಕಟಿಸಿ.',
    'views': 'ವೀಕ್ಷಣೆಗಳು',
    'likes': 'ಲೈಕ್‌ಗಳು',
    'comments': 'ಪ್ರತಿಕ್ರಿಯೆಗಳು',
    'shares': 'ಹಂಚಿಕೆಗಳು',
    'recently_viewed': 'ಇತ್ತೀಚೆಗೆ ನೋಡಿದವು',
    'nothing_viewed': 'ಇನ್ನೂ ಏನೂ ನೋಡಿಲ್ಲ — ಫೀಡ್ ಸ್ವೈಪ್ ಮಾಡಿ.',
    'your_activity': 'ನಿಮ್ಮ ಚಟುವಟಿಕೆ',
    'activity_sub': 'ಈ ಅಧಿವೇಶನದಲ್ಲಿ ನಿಮ್ಮ ವೀಕ್ಷಣೆಗಳು ಮತ್ತು ಹಂಚಿಕೆಗಳು.',
    'viewed': 'ನೋಡಿದವು',
    'shared': 'ಹಂಚಿಕೊಂಡವು',
    'messages_title': 'ಸಂದೇಶಗಳು',
    'tagline': 'ಸಣ್ಣ ಸುದ್ದಿಗಳು, ಸೆಕೆಂಡುಗಳಲ್ಲಿ ಸ್ವೈಪ್ ಮಾಡಿ',
    'photo_prefix': 'ಫೋಟೋ',
    'goal_suffix': 'ಗುರಿ',
    'welcome_title': 'InstaNews ಗೆ ಸ್ವಾಗತ',
    'post_news_title': 'ಸುದ್ದಿ ಪೋಸ್ಟ್ ಮಾಡಿ',
    'continue_guest': 'ಅತಿಥಿಯಾಗಿ ಮುಂದುವರಿಯಿರಿ',
    'where_title': 'ನೀವು ಎಲ್ಲಿ ವಾಸಿಸುತ್ತೀರಿ?',
    'where_sub':
        'ನಿಮ್ಮ ಪ್ರದೇಶದ ಸುದ್ದಿ ಮೊದಲು ಬರುತ್ತದೆ, ಆ್ಯಪ್ ನಿಮ್ಮ ಭಾಷೆಗೆ ಬದಲಾಗುತ್ತದೆ.',
    'use_location': 'ನನ್ನ ಸ್ಥಳವನ್ನು ಬಳಸಿ',
    'choose_state': 'ನಿಮ್ಮ ರಾಜ್ಯ ಅಥವಾ ನಗರವನ್ನು ಆಯ್ಕೆಮಾಡಿ',
    'location_failed': 'ನಿಮ್ಮ ಸ್ಥಳ ಸಿಗಲಿಲ್ಲ. ಕೆಳಗೆ ನಿಮ್ಮ ರಾಜ್ಯವನ್ನು ಆಯ್ಕೆಮಾಡಿ.',
    'location_private': 'ನಿಮ್ಮ ಸ್ಥಳ ಈ ಫೋನ್‌ನಲ್ಲೇ ಇರುತ್ತದೆ.',
    'language': 'ಭಾಷೆ',
    'next': 'ಮುಂದೆ',
    'topics': 'ವಿಷಯಗಳು',
    'topics_title': 'ನೀವು ಏನು ಓದಲು ಬಯಸುತ್ತೀರಿ?',
    'topics_sub':
        'ಕನಿಷ್ಠ ಒಂದನ್ನು ಆಯ್ಕೆಮಾಡಿ. ಇವು ನಿಮ್ಮ ಫೀಡ್‌ನಲ್ಲಿ ಮೊದಲು ಬರುತ್ತವೆ.',
    'start_reading': 'ಓದಲು ಪ್ರಾರಂಭಿಸಿ',
    'search_place': 'ರಾಜ್ಯ ಅಥವಾ ನಗರ ಹುಡುಕಿ',
    'all_india': 'ಇಡೀ ಭಾರತ',
    'cat_jobs': 'ಉದ್ಯೋಗಗಳು',
    'job_role': 'ಹುದ್ದೆ',
    'vacancies': 'ಖಾಲಿ ಹುದ್ದೆಗಳು',
    'eligibility': 'ಅರ್ಹತೆ',
    'start_date': 'ಪ್ರಾರಂಭ ದಿನಾಂಕ',
    'last_date': 'ಕೊನೆಯ ದಿನಾಂಕ',
    'fee': 'ಶುಲ್ಕ',
    'see_notice': 'ಅಧಿಕೃತ ಅಧಿಸೂಚನೆ ನೋಡಿ',
    'apply_now': 'ಅರ್ಜಿ ಸಲ್ಲಿಸಿ',
    'official_site': 'ಅಧಿಕೃತ ವೆಬ್‌ಸೈಟ್',
    'job_warning':
        'ಅರ್ಜಿ ಸಲ್ಲಿಸುವ ಅಥವಾ ಶುಲ್ಕ ಪಾವತಿಸುವ ಮೊದಲು ಅಧಿಕೃತ ಅಧಿಸೂಚನೆ ನೋಡಿ.',
    'follow': 'ಫಾಲೋ',
    'notifications': 'ಅಧಿಸೂಚನೆಗಳು',
    'mark_all_read': 'ಎಲ್ಲವನ್ನೂ ಓದಿದೆ ಎಂದು ಗುರುತಿಸಿ',
    'all_caught_up': 'ಹೊಸ ಅಧಿಸೂಚನೆಗಳಿಲ್ಲ',
    'headline_hint': 'ಶೀರ್ಷಿಕೆ',
    'story_hint': 'ಏನಾಯಿತು? ಯಾರು, ಎಲ್ಲಿ, ಯಾವಾಗ?',
    'add_photo': 'ಫೋಟೋ ಸೇರಿಸಿ',
    'take_photo': 'ಫೋಟೋ ತೆಗೆಯಿರಿ',
    'choose_photo': 'ಗ್ಯಾಲರಿಯಿಂದ ಆಯ್ಕೆಮಾಡಿ',
    'add_location': 'ಸ್ಥಳ ಸೇರಿಸಿ',
    'post_note': 'ಪ್ರತಿ ಪೋಸ್ಟ್ ಪರಿಶೀಲಿಸಿದ ನಂತರವೇ “User Submitted” ಎಂದು ಫೀಡ್‌ನಲ್ಲಿ ಕಾಣಿಸುತ್ತದೆ.',
    'post_done': 'ಕಳುಹಿಸಲಾಗಿದೆ. ಅನುಮೋದನೆಯ ನಂತರ ಫೀಡ್‌ನಲ್ಲಿ ಕಾಣಿಸುತ್ತದೆ.',
    'post_failed': 'ಈಗ ಪೋಸ್ಟ್ ಆಗಲಿಲ್ಲ. ಸ್ವಲ್ಪ ಸಮಯದ ನಂತರ ಪ್ರಯತ್ನಿಸಿ; ನೀವು ಬರೆದದ್ದು ಇಲ್ಲೇ ಇದೆ.',
    'photo_failed': 'ಫೋಟೋ ಅಪ್‌ಲೋಡ್ ಆಗಲಿಲ್ಲ. ಮತ್ತೆ ಪ್ರಯತ್ನಿಸಿ ಅಥವಾ ಅದನ್ನು ತೆಗೆದು ಪೋಸ್ಟ್ ಮಾಡಿ.',
    'headline_empty': 'ಶೀರ್ಷಿಕೆ ಬರೆಯಿರಿ.',
    'headline_long': 'ಶೀರ್ಷಿಕೆ 10 ಪದಗಳೊಳಗೆ ಇರಲಿ.',
    'story_short': 'ಕನಿಷ್ಠ 20 ಪದಗಳನ್ನು ಬರೆಯಿರಿ. ಸುಮಾರು 60 ಉತ್ತಮ.',
    'post_limit': 'ಇಂದಿನ 10 ಪೋಸ್ಟ್‌ಗಳ ಮಿತಿ ಮುಗಿದಿದೆ. ನಾಳೆ ಪ್ರಯತ್ನಿಸಿ.',
    'signin_post': 'ಸುದ್ದಿ ಪೋಸ್ಟ್ ಮಾಡಲು ಸೈನ್ ಇನ್ ಮಾಡಿ',
    'signin_chat': 'ಚಾಟ್ ಮಾಡಲು ಸೈನ್ ಇನ್ ಮಾಡಿ',
    'signin_chat_sub': 'ಇತರ ಓದುಗರು ನಿಮ್ಮ ಸಂದೇಶಗಳನ್ನು ನೋಡಲಾರರು.',
    'search_people': 'ಹೆಸರು ಅಥವಾ @username ಹುಡುಕಿ',
    'no_chats': 'ಇನ್ನೂ ಚಾಟ್‌ಗಳಿಲ್ಲ. ಸ್ನೇಹಿತರ ಹೆಸರು ಅಥವಾ @username ಹುಡುಕಿ.',
    'suggested_people': 'ಸೂಚಿಸಿದ ಜನರು',
    'suggested_reporters': 'ಫಾಲೋ ಮಾಡಲು ವರದಿಗಾರರು',
    'sign_up': 'ಸೈನ್ ಅಪ್',
    'log_in': 'ಲಾಗಿನ್',
    'sign_up_or_log_in': 'ಸೈನ್ ಅಪ್ ಅಥವಾ ಲಾಗಿನ್',
    'create_account': 'ಖಾತೆ ತೆರೆಯಿರಿ',
    'your_name': 'ನಿಮ್ಮ ಹೆಸರು',
    'password': 'ಪಾಸ್‌ವರ್ಡ್',
    'have_account': 'ಖಾತೆ ಇದೆಯೇ? ಲಾಗಿನ್ ಮಾಡಿ',
    'new_here': 'ಹೊಸಬರೇ? ಖಾತೆ ತೆರೆಯಿರಿ',
    'or': 'ಅಥವಾ',
    'password_note': 'ನಾವು ಇಮೇಲ್ ಅಥವಾ ಫೋನ್ ಕೇಳುವುದಿಲ್ಲ, ಆದ್ದರಿಂದ ಮರೆತ ಪಾಸ್‌ವರ್ಡ್ ಮರಳಿ ಸಿಗುವುದಿಲ್ಲ. ಜೋಪಾನವಾಗಿಡಿ.',
    'password_short': 'ಕನಿಷ್ಠ 8 ಅಕ್ಷರಗಳನ್ನು ಬಳಸಿ.',
    'password_same': 'ಪಾಸ್‌ವರ್ಡ್ ಬಳಕೆದಾರ ಹೆಸರಿಗಿಂತ ಬೇರೆಯಾಗಿರಬೇಕು.',
    'username_bad': '3 ರಿಂದ 20 ಇಂಗ್ಲಿಷ್ ಅಕ್ಷರ ಅಥವಾ ಅಂಕಿಗಳು; ಮೊದಲು ಅಕ್ಷರ ಇರಲಿ.',
    'username_refused': 'ಈ ಹೆಸರಿಗೆ ಅನುಮತಿ ಇಲ್ಲ. ಬೇರೆಯದನ್ನು ಆರಿಸಿ.',
    'wrong_login': 'ಬಳಕೆದಾರ ಹೆಸರು ಅಥವಾ ಪಾಸ್‌ವರ್ಡ್ ತಪ್ಪು.',
    'try_later': 'ಈಗ ಆಗಲಿಲ್ಲ. ಸ್ವಲ್ಪ ಸಮಯದ ನಂತರ ಪ್ರಯತ್ನಿಸಿ.',
    'start_title': 'ನಿಮ್ಮ ಊರಿನ ಸುದ್ದಿ, ನಿಮ್ಮ ಭಾಷೆಯಲ್ಲಿ',
    'start_sub': 'ಕ್ರಿಕೆಟ್, ಉದ್ಯೋಗ, ಸಿನಿಮಾ, ಮಾರುಕಟ್ಟೆ ಸುದ್ದಿ 60 ಪದಗಳಲ್ಲಿ.',
    'username_label': 'ಬಳಕೆದಾರ ಹೆಸರು',
    'username_taken': 'ಈ ಹೆಸರು ಈಗಾಗಲೇ ಇದೆ',
    'privacy': 'ಗೌಪ್ಯತೆ',
    'profile_picture': 'ಪ್ರೊಫೈಲ್ ಚಿತ್ರ',
    'own_photo': 'ಫೋಟೋ ಆಯ್ಕೆಮಾಡಿ',
    'photo_needs_account': 'ನಿಮ್ಮ ಸ್ವಂತ ಫೋಟೋ ಹಾಕಲು ಲಾಗಿನ್ ಆಗಿ.',
    'picture_failed': 'ಚಿತ್ರ ಉಳಿಸಲಾಗಲಿಲ್ಲ. ಮತ್ತೆ ಪ್ರಯತ್ನಿಸಿ.',
    'report_post': 'ಈ ಪೋಸ್ಟ್ ಅನ್ನು ವರದಿ ಮಾಡಿ',
    'report_comment': 'ಈ ಕಾಮೆಂಟ್ ಅನ್ನು ವರದಿ ಮಾಡಿ',
    'report_false': 'ಸುಳ್ಳು ಅಥವಾ ದಾರಿತಪ್ಪಿಸುವ ಮಾಹಿತಿ',
    'report_photo': 'ತಪ್ಪು ಫೋಟೋ',
    'report_abuse': 'ದ್ವೇಷ ಅಥವಾ ನಿಂದನೆ',
    'report_adult': 'ಹಿಂಸೆ ಅಥವಾ ಅಶ್ಲೀಲ',
    'report_spam': 'ಸ್ಪ್ಯಾಮ್ ಅಥವಾ ಜಾಹೀರಾತು',
    'report_copyright': 'ಅನುಮತಿಯಿಲ್ಲದೆ ನಕಲು ಮಾಡಲಾಗಿದೆ',
    'report_other': 'ಬೇರೆ ಕಾರಣ',
    'report_details': 'ಏನು ತಪ್ಪಾಗಿದೆ?',
    'report_send': 'ವರದಿ ಕಳುಹಿಸಿ',
    'report_thanks':
        'ಧನ್ಯವಾದಗಳು. ನಾವು ಪರಿಶೀಲಿಸುತ್ತೇವೆ, ಇದು ನಿಮಗೆ ಮತ್ತೆ ಕಾಣಿಸುವುದಿಲ್ಲ.',
    'edit_comment': 'ಕಾಮೆಂಟ್ ಬದಲಿಸಿ',
    'delete_comment': 'ಕಾಮೆಂಟ್ ಅಳಿಸಿ',
    'delete_post': 'ಈ ಪೋಸ್ಟ್ ಅಳಿಸಬೇಕೇ?',
    'delete_post_note': 'ಇದು ಕಾಮೆಂಟ್‌ಗಳೊಂದಿಗೆ ಎಲ್ಲರಿಗೂ ಅಳಿಸಲಾಗುತ್ತದೆ.',
    'post_deleted': 'ನಿಮ್ಮ ಪೋಸ್ಟ್ ಅಳಿಸಲಾಗಿದೆ.',
    'edited': 'ಬದಲಿಸಲಾಗಿದೆ',
    'delete': 'ಅಳಿಸಿ',
    'cancel': 'ರದ್ದುಮಾಡಿ',
    'save': 'ಉಳಿಸಿ',
    'ok': 'ಸರಿ',
    'share': 'ಹಂಚಿಕೊಳ್ಳಿ',
  },
  'ml': {
    'read_source': 'മുഴുവൻ വാർത്ത',
    'save_action': 'സേവ്',
    'nav_news': 'വാർത്തകൾ',
    'nav_chats': 'ചാറ്റുകൾ',
    'nav_post': 'പോസ്റ്റ്',
    'nav_saved': 'സേവ് ചെയ്തവ',
    'nav_me': 'ഞാൻ',
    'search_news': 'വാർത്തകൾ തിരയുക',
    'search_topics_sub': 'വിഷയങ്ങൾ, ആളുകൾ, സ്ഥലങ്ങൾ',
    'search_label': 'തിരയുക',
    'search_hint': 'വിഷയം, കീവേഡ് അല്ലെങ്കിൽ @ഹാൻഡിൽ',
    'search_empty_hint':
        'വിഷയം, കീവേഡ്, സ്ഥലം അല്ലെങ്കിൽ @ഹാൻഡിൽ ഉപയോഗിച്ച് തിരയുക.',
    'nothing_found': '"{q}" ന് ഒന്നും കണ്ടെത്തിയില്ല',
    'categories': 'വിഭാഗങ്ങൾ',
    'your_goal': 'നിങ്ങളുടെ ലക്ഷ്യം',
    'goal_question': 'നിങ്ങൾ എന്താകാൻ ആഗ്രഹിക്കുന്നു?',
    'goal_desc': 'ലക്ഷ്യം വെക്കുക, നിങ്ങളുടെ ഫീഡ് പൊരുത്തപ്പെടുന്ന വാർത്തകളിലും പ്രചോദനത്തിലും യഥാർത്ഥ യാത്രകളിലും ശ്രദ്ധ കേന്ദ്രീകരിക്കും.',
    'goal_hint': 'ഉദാ. എനിക്ക് ക്രിക്കറ്ററാകണം',
    'set_my_goal': 'എന്റെ ലക്ഷ്യം വെക്കുക',
    'reset_algorithm': 'അൽഗോരിതം പുനഃക്രമീകരിക്കുക',
    'your_interests': 'താൽപ്പര്യങ്ങൾ',
    'goal_filtered_note': 'ഫീഡ് ഈ താൽപ്പര്യങ്ങളിലേക്ക് മാത്രം പരിമിതപ്പെടുത്തിയിരിക്കുന്നു — മറ്റൊരു ശ്രദ്ധ വ്യതിയാനവുമില്ല.',
    'goal_set_msg': 'ലക്ഷ്യം വെച്ചു — ഫീഡ് നിങ്ങളുടെ താൽപ്പര്യങ്ങളിലേക്ക് ഫിൽട്ടർ ചെയ്തു. എപ്പോൾ വേണമെങ്കിലും പുനഃക്രമീകരിച്ച് മായ്ക്കുക.',
    'no_match_msg': '"{prompt}" നോട് പൊരുത്തപ്പെടുന്ന വാർത്തകൾ ഇതുവരെ ഇല്ല — ഏറ്റവും പുതിയ വാർത്തകൾ കാണിക്കുന്നു. പൊരുത്തപ്പെടുന്ന വാർത്തകൾ പ്രസിദ്ധീകരിക്കുമ്പോൾ ഇവിടെ വരും.',
    'algorithm_reset_msg':
        'അൽഗോരിതം പുനഃക്രമീകരിച്ചു — സാധാരണ ഫീഡിലേക്ക് മടങ്ങുക.',
    'empty_title': 'ഇവിടെ ഇതുവരെ ഒന്നുമില്ല',
    'following_empty': 'ഫോളോയിംഗിൽ, നിങ്ങൾ പിന്തുടരുന്ന ആളുകളുടെ കാർഡുകളും നിങ്ങൾ സേവ് ചെയ്ത കാർഡുകളും കാണാം. പ്രൊഫൈൽ കാണാനും പിന്തുടരാനും രചയിതാവിനെ ടാപ്പ് ചെയ്യുക.',
    'browse_all': 'എല്ലാ വാർത്തകളും കാണുക',
    'clear_goal_browse': 'ലക്ഷ്യം മായിച്ച് എല്ലാം കാണുക',
    'cat_all': 'എല്ലാ വാർത്തകൾ',
    'cat_local': 'പ്രാദേശിക വാർത്തകൾ',
    'cat_stock': 'സ്റ്റോക്ക് മാർക്കറ്റ്',
    'cat_sports': 'കായികം',
    'cat_movies': 'സിനിമകൾ',
    'cat_tech': 'സാങ്കേതികം',
    'cat_following': 'ഫോളോയിംഗ്',
    'profile_title': 'പ്രൊഫൈൽ',
    'citizen_reporter': 'പൗര റിപ്പോർട്ടർ',
    'continue_google': 'Google ഉപയോഗിച്ച് തുടരുക',
    'signed_in_google': 'Google ഉപയോഗിച്ച് സൈൻ ഇൻ ചെയ്തു',
    'sign_out': 'സൈൻ ഔട്ട്',
    'account': 'അക്കൗണ്ട്',
    'install_title': 'InstaNews ആപ്പ് ഇൻസ്റ്റാൾ ചെയ്യുക',
    'install_sub': 'പൂർണ്ണ സ്‌ക്രീൻ അനുഭവത്തിനായി InstaNews നിങ്ങളുടെ ഹോം സ്‌ക്രീനിൽ ചേർക്കുക.',
    'install_sub_alt': 'Chrome/Edge-ൽ instanews.live തുറന്ന് ബ്രൗസറിന്റെ ഇൻസ്റ്റാൾ ഓപ്ഷൻ ഉപയോഗിക്കുക.',
    'installed_title': 'InstaNews ഇൻസ്റ്റാൾ ചെയ്തു',
    'installed_sub': 'നിങ്ങൾ ഇൻസ്റ്റാൾ ചെയ്ത ആപ്പാണ് ഉപയോഗിക്കുന്നത്. ബ്രൗസർ ബാറുകളില്ല — വാർത്തകൾ മാത്രം.',
    'install_app': 'ആപ്പ് ഇൻസ്റ്റാൾ ചെയ്യുക',
    'installed': 'ഇൻസ്റ്റാൾ ചെയ്തു',
    'invite_friends': 'സുഹൃത്തുക്കളെ ക്ഷണിക്കുക',
    'invite_sub': 'നിങ്ങളുടെ സുഹൃത്തുക്കളുമായി InstaNews പങ്കിടുക.',
    'copy_invite_link': 'ക്ഷണ ലിങ്ക് പകർത്തുക',
    'invite_link_copied': 'ക്ഷണ ലിങ്ക് പകർത്തി',
    'liked': 'ലൈക്ക് ചെയ്തവ',
    'saved': 'സേവ് ചെയ്തവ',
    'commented': 'അഭിപ്രായമിട്ടവ',
    'followers': 'അനുയായികൾ',
    'posts': 'പോസ്റ്റുകൾ',
    'my_posts': 'എന്റെ പോസ്റ്റുകൾ',
    'no_posts_yet': 'ഇതുവരെ പോസ്റ്റുകളില്ല — പോസ്റ്റ് ടാബ് ടാപ്പ് ചെയ്ത് നിങ്ങളുടെ ആദ്യ വാർത്ത പ്രസിദ്ധീകരിക്കുക.',
    'views': 'കാഴ്ചകൾ',
    'likes': 'ലൈക്കുകൾ',
    'comments': 'അഭിപ്രായങ്ങൾ',
    'shares': 'പങ്കിടലുകൾ',
    'recently_viewed': 'അടുത്തിടെ കണ്ടവ',
    'nothing_viewed': 'ഇതുവരെ ഒന്നും കണ്ടിട്ടില്ല — ഫീഡ് സ്വൈപ്പ് ചെയ്യുക.',
    'your_activity': 'നിങ്ങളുടെ പ്രവർത്തനം',
    'activity_sub': 'ഈ സെഷനിൽ നിങ്ങളുടെ കാഴ്ചകളും പങ്കിടലുകളും.',
    'viewed': 'കണ്ടവ',
    'shared': 'പങ്കിട്ടവ',
    'messages_title': 'സന്ദേശങ്ങൾ',
    'tagline': 'ചെറിയ വാർത്തകൾ, സെക്കൻഡുകൾക്കുള്ളിൽ സ്വൈപ്പ് ചെയ്യുക',
    'photo_prefix': 'ഫോട്ടോ',
    'goal_suffix': 'ലക്ഷ്യം',
    'welcome_title': 'InstaNews-ലേക്ക് സ്വാഗതം',
    'post_news_title': 'വാർത്ത പോസ്റ്റ് ചെയ്യുക',
    'continue_guest': 'അതിഥിയായി തുടരുക',
    'where_title': 'നിങ്ങൾ എവിടെയാണ് താമസിക്കുന്നത്?',
    'where_sub': 'നിങ്ങളുടെ പ്രദേശത്തെ വാർത്തകൾ ആദ്യം വരും, ആപ്പ് നിങ്ങളുടെ ഭാഷയിലേക്ക് മാറും.',
    'use_location': 'എന്റെ ലൊക്കേഷൻ ഉപയോഗിക്കുക',
    'choose_state': 'നിങ്ങളുടെ സംസ്ഥാനമോ നഗരമോ തിരഞ്ഞെടുക്കുക',
    'location_failed':
        'ലൊക്കേഷൻ ലഭിച്ചില്ല. താഴെ നിങ്ങളുടെ സംസ്ഥാനം തിരഞ്ഞെടുക്കുക.',
    'location_private': 'നിങ്ങളുടെ ലൊക്കേഷൻ ഈ ഫോണിൽ മാത്രം നിലനിൽക്കും.',
    'language': 'ഭാഷ',
    'next': 'അടുത്തത്',
    'topics': 'വിഷയങ്ങൾ',
    'topics_title': 'നിങ്ങൾക്ക് എന്താണ് വായിക്കേണ്ടത്?',
    'topics_sub':
        'കുറഞ്ഞത് ഒന്ന് തിരഞ്ഞെടുക്കുക. ഇവ നിങ്ങളുടെ ഫീഡിൽ ആദ്യം വരും.',
    'start_reading': 'വായന തുടങ്ങുക',
    'search_place': 'സംസ്ഥാനമോ നഗരമോ തിരയുക',
    'all_india': 'ഇന്ത്യ മുഴുവൻ',
    'cat_jobs': 'ജോലികൾ',
    'job_role': 'തസ്തിക',
    'vacancies': 'ഒഴിവുകൾ',
    'eligibility': 'യോഗ്യത',
    'start_date': 'തുടങ്ങുന്ന തീയതി',
    'last_date': 'അവസാന തീയതി',
    'fee': 'ഫീസ്',
    'see_notice': 'ഔദ്യോഗിക അറിയിപ്പ് കാണുക',
    'apply_now': 'അപേക്ഷിക്കുക',
    'official_site': 'ഔദ്യോഗിക വെബ്സൈറ്റ്',
    'job_warning': 'അപേക്ഷിക്കുന്നതിനോ ഫീസ് അടയ്ക്കുന്നതിനോ മുമ്പ് ഔദ്യോഗിക അറിയിപ്പ് കാണുക.',
    'follow': 'ഫോളോ',
    'notifications': 'അറിയിപ്പുകൾ',
    'mark_all_read': 'എല്ലാം വായിച്ചതായി അടയാളപ്പെടുത്തുക',
    'all_caught_up': 'പുതിയ അറിയിപ്പുകളില്ല',
    'headline_hint': 'തലക്കെട്ട്',
    'story_hint': 'എന്താണ് സംഭവിച്ചത്? ആര്, എവിടെ, എപ്പോൾ?',
    'add_photo': 'ഫോട്ടോ ചേർക്കുക',
    'take_photo': 'ഫോട്ടോ എടുക്കുക',
    'choose_photo': 'ഗാലറിയിൽ നിന്ന് തിരഞ്ഞെടുക്കുക',
    'add_location': 'സ്ഥലം ചേർക്കുക',
    'post_note':
        'ഓരോ പോസ്റ്റും പരിശോധിച്ച ശേഷമേ “User Submitted” എന്ന് ഫീഡിൽ കാണിക്കൂ.',
    'post_done': 'അയച്ചു. അംഗീകരിച്ചാൽ ഫീഡിൽ കാണാം.',
    'post_failed': 'ഇപ്പോൾ പോസ്റ്റ് ചെയ്യാനായില്ല. പിന്നീട് ശ്രമിക്കുക; നിങ്ങൾ എഴുതിയത് ഇവിടെത്തന്നെയുണ്ട്.',
    'photo_failed': 'ഫോട്ടോ അപ്‌ലോഡ് ആയില്ല. വീണ്ടും ശ്രമിക്കുക, അല്ലെങ്കിൽ അത് നീക്കി പോസ്റ്റ് ചെയ്യുക.',
    'headline_empty': 'തലക്കെട്ട് എഴുതുക.',
    'headline_long': 'തലക്കെട്ട് 10 വാക്കിൽ ഒതുക്കുക.',
    'story_short': 'കുറഞ്ഞത് 20 വാക്ക് എഴുതുക. ഏകദേശം 60 ആണ് നല്ലത്.',
    'post_limit': 'ഇന്നത്തെ 10 പോസ്റ്റുകളുടെ പരിധി കഴിഞ്ഞു. നാളെ ശ്രമിക്കുക.',
    'signin_post': 'വാർത്ത പോസ്റ്റ് ചെയ്യാൻ സൈൻ ഇൻ ചെയ്യുക',
    'signin_chat': 'ചാറ്റ് ചെയ്യാൻ സൈൻ ഇൻ ചെയ്യുക',
    'signin_chat_sub': 'മറ്റ് വായനക്കാർക്ക് നിങ്ങളുടെ സന്ദേശങ്ങൾ കാണാനാവില്ല.',
    'search_people': 'പേര് അല്ലെങ്കിൽ @username തിരയുക',
    'no_chats': 'ചാറ്റുകൾ ഇല്ല. സുഹൃത്തിന്റെ പേരോ @username ഓ തിരയുക.',
    'suggested_people': 'നിർദ്ദേശിക്കുന്നവർ',
    'suggested_reporters': 'ഫോളോ ചെയ്യാൻ റിപ്പോർട്ടർമാർ',
    'sign_up': 'സൈൻ അപ്പ്',
    'log_in': 'ലോഗിൻ',
    'sign_up_or_log_in': 'സൈൻ അപ്പ് അല്ലെങ്കിൽ ലോഗിൻ',
    'create_account': 'അക്കൗണ്ട് തുറക്കുക',
    'your_name': 'നിങ്ങളുടെ പേര്',
    'password': 'പാസ്‌വേഡ്',
    'have_account': 'അക്കൗണ്ട് ഉണ്ടോ? ലോഗിൻ ചെയ്യുക',
    'new_here': 'പുതിയ ആളാണോ? അക്കൗണ്ട് തുറക്കുക',
    'or': 'അല്ലെങ്കിൽ',
    'password_note': 'ഇമെയിലോ ഫോൺ നമ്പറോ ചോദിക്കുന്നില്ല; അതിനാൽ മറന്ന പാസ്‌വേഡ് വീണ്ടെടുക്കാനാവില്ല. സൂക്ഷിച്ചു വയ്ക്കുക.',
    'password_short': 'കുറഞ്ഞത് 8 അക്ഷരങ്ങൾ ഉപയോഗിക്കുക.',
    'password_same': 'പാസ്‌വേഡ് യൂസർനെയിമിൽ നിന്ന് വ്യത്യസ്തമായിരിക്കണം.',
    'username_bad':
        '3 മുതൽ 20 വരെ ഇംഗ്ലീഷ് അക്ഷരങ്ങളോ അക്കങ്ങളോ; ആദ്യം അക്ഷരം വേണം.',
    'username_refused': 'ഈ യൂസർനെയിം അനുവദനീയമല്ല. മറ്റൊന്ന് തിരഞ്ഞെടുക്കുക.',
    'wrong_login': 'യൂസർനെയിം അല്ലെങ്കിൽ പാസ്‌വേഡ് തെറ്റാണ്.',
    'try_later': 'ഇപ്പോൾ കഴിഞ്ഞില്ല. പിന്നീട് ശ്രമിക്കുക.',
    'start_title': 'നിങ്ങളുടെ നാട്ടിലെ വാർത്തകൾ, നിങ്ങളുടെ ഭാഷയിൽ',
    'start_sub': 'ക്രിക്കറ്റ്, ജോലി, സിനിമ, വിപണി വാർത്തകൾ 60 വാക്കിൽ.',
    'username_label': 'യൂസർനെയിം',
    'username_taken': 'ഈ യൂസർനെയിം നിലവിലുണ്ട്',
    'privacy': 'സ്വകാര്യത',
    'profile_picture': 'പ്രൊഫൈൽ ചിത്രം',
    'own_photo': 'ഫോട്ടോ തിരഞ്ഞെടുക്കുക',
    'photo_needs_account': 'സ്വന്തം ഫോട്ടോ ഉപയോഗിക്കാൻ ലോഗിൻ ചെയ്യുക.',
    'picture_failed': 'ചിത്രം സേവ് ചെയ്യാനായില്ല. വീണ്ടും ശ്രമിക്കുക.',
    'report_post': 'ഈ പോസ്റ്റ് റിപ്പോർട്ട് ചെയ്യുക',
    'report_comment': 'ഈ കമന്റ് റിപ്പോർട്ട് ചെയ്യുക',
    'report_false': 'തെറ്റായ വിവരം',
    'report_photo': 'തെറ്റായ ഫോട്ടോ',
    'report_abuse': 'വിദ്വേഷം അല്ലെങ്കിൽ അധിക്ഷേപം',
    'report_adult': 'അക്രമം അല്ലെങ്കിൽ അശ്ലീലം',
    'report_spam': 'സ്പാം അല്ലെങ്കിൽ പരസ്യം',
    'report_copyright': 'അനുവാദമില്ലാതെ പകർത്തിയത്',
    'report_other': 'മറ്റൊരു കാരണം',
    'report_details': 'എന്താണ് തെറ്റ്?',
    'report_send': 'റിപ്പോർട്ട് അയയ്ക്കുക',
    'report_thanks':
        'നന്ദി. ഞങ്ങൾ പരിശോധിക്കും, ഇത് നിങ്ങൾക്ക് വീണ്ടും കാണില്ല.',
    'edit_comment': 'കമന്റ് തിരുത്തുക',
    'delete_comment': 'കമന്റ് നീക്കുക',
    'delete_post': 'ഈ പോസ്റ്റ് നീക്കണോ?',
    'delete_post_note': 'കമന്റുകൾ ഉൾപ്പെടെ എല്ലാവർക്കും നീക്കപ്പെടും.',
    'post_deleted': 'നിങ്ങളുടെ പോസ്റ്റ് നീക്കി.',
    'edited': 'തിരുത്തി',
    'delete': 'നീക്കുക',
    'cancel': 'റദ്ദാക്കുക',
    'save': 'സേവ് ചെയ്യുക',
    'ok': 'ശരി',
    'share': 'ഷെയർ ചെയ്യുക',
  },
  'mr': {
    'read_source': 'पूर्ण बातमी',
    'save_action': 'सेव्ह',
    'nav_news': 'बातम्या',
    'nav_chats': 'चॅट',
    'nav_post': 'पोस्ट',
    'nav_saved': 'जतन केलेले',
    'nav_me': 'मी',
    'search_news': 'बातम्या शोधा',
    'search_topics_sub': 'विषय, लोक, ठिकाणे',
    'search_label': 'शोधा',
    'search_hint': 'विषय, कीवर्ड किंवा @हँडल',
    'search_empty_hint': 'विषय, कीवर्ड, ठिकाण किंवा @हँडलने शोधा.',
    'nothing_found': '"{q}" साठी काहीही सापडले नाही',
    'categories': 'श्रेणी',
    'your_goal': 'तुमचे ध्येय',
    'goal_question': 'तुम्हाला काय व्हायचे आहे?',
    'goal_desc': 'ध्येय ठरवा आणि तुमचा फीड जुळणाऱ्या बातम्या, प्रेरणा आणि खऱ्या प्रवासांवर लक्ष केंद्रित करेल.',
    'goal_hint': 'उदा. मला क्रिकेटपटू व्हायचे आहे',
    'set_my_goal': 'माझे ध्येय ठरवा',
    'reset_algorithm': 'अल्गोरिदम रीसेट करा',
    'your_interests': 'आवडी',
    'goal_filtered_note':
        'फीड फक्त या आवर्डीपुरताच मर्यादित आहे — इतर विचलन नाही.',
    'goal_set_msg': 'ध्येय ठरले — फीड तुमच्या आवर्डीप्रमाणे फिल्टर झाला. कधीही रीसेट करून साफ करा.',
    'no_match_msg': '"{prompt}" शी जुळणाऱ्या बातम्या अजून नाहीत — ताज्या बातम्या दाखवत आहोत. जुळणाऱ्या बातम्या प्रकाशित झाल्यावर इथे दिसतील.',
    'algorithm_reset_msg': 'अल्गोरिदम रीसेट — नेहमीच्या फीडवर परत.',
    'empty_title': 'इथे अजून काही नाही',
    'following_empty': 'फॉलोइंगमध्ये, तुम्ही फॉलो केलेल्या लोकांची कार्डे आणि तुमची जतन केलेली कार्डे दिसतात. प्रोफाइल पाहण्यासाठी आणि फॉलो करण्यासाठी लेखकावर टॅप करा.',
    'browse_all': 'सर्व बातम्या पहा',
    'clear_goal_browse': 'ध्येय साफ करून सर्व पहा',
    'cat_all': 'सर्व बातम्या',
    'cat_local': 'स्थानिक बातम्या',
    'cat_stock': 'शेअर बाजार',
    'cat_sports': 'क्रीडा',
    'cat_movies': 'चित्रपट',
    'cat_tech': 'तंत्रज्ञान',
    'cat_following': 'फॉलोइंग',
    'profile_title': 'प्रोफाइल',
    'citizen_reporter': 'नागरिक पत्रकार',
    'continue_google': 'Google सह पुढे जा',
    'signed_in_google': 'Google सह साइन इन झाले',
    'sign_out': 'साइन आउट',
    'account': 'खाते',
    'install_title': 'InstaNews अॅप इंस्टॉल करा',
    'install_sub':
        'पूर्ण-स्क्रीन अनुभवासाठी InstaNews तुमच्या होम स्क्रीनवर जोडा.',
    'install_sub_alt': 'Chrome/Edge मध्ये instanews.live उघडा, मग ब्राउझरचा इंस्टॉल पर्याय वापरा.',
    'installed_title': 'InstaNews इंस्टॉल आहे',
    'installed_sub': 'तुम्ही इंस्टॉल केलेले अॅप वापरत आहात. ब्राउझर बार नाहीत — फक्त बातम्या.',
    'install_app': 'अॅप इंस्टॉल करा',
    'installed': 'इंस्टॉल आहे',
    'invite_friends': 'मित्रांना आमंत्रित करा',
    'invite_sub': 'तुमच्या मित्रांसोबत InstaNews शेअर करा.',
    'copy_invite_link': 'आमंत्रण लिंक कॉपी करा',
    'invite_link_copied': 'आमंत्रण लिंक कॉपी झाली',
    'liked': 'लाइक केलेले',
    'saved': 'जतन केलेले',
    'commented': 'टिप्पणी केलेले',
    'followers': 'फॉलोअर्स',
    'posts': 'पोस्ट',
    'my_posts': 'माझ्या पोस्ट',
    'no_posts_yet':
        'अजून पोस्ट नाहीत — पोस्ट टॅब टॅप करून तुमची पहिली बातमी प्रकाशित करा.',
    'views': 'पाहण्या',
    'likes': 'लाइक्स',
    'comments': 'टिप्पण्या',
    'shares': 'शेअर्स',
    'recently_viewed': 'अलीकडे पाहिलेले',
    'nothing_viewed': 'अजून काहीही पाहिले नाही — फीड स्वाइप करा.',
    'your_activity': 'तुमची क्रिया',
    'activity_sub': 'या सत्रात तुमची दृश्ये आणि शेअर्स.',
    'viewed': 'पाहिलेले',
    'shared': 'शेअर केलेले',
    'messages_title': 'संदेश',
    'tagline': 'लहान बातम्या, सेकंदात स्वाइप करा',
    'photo_prefix': 'फोटो',
    'goal_suffix': 'ध्येय',
    'welcome_title': 'InstaNews मध्ये स्वागत आहे',
    'post_news_title': 'बातमी पोस्ट करा',
    'continue_guest': 'पाहुणे म्हणून पुढे जा',
    'where_title': 'तुम्ही कुठे राहता?',
    'where_sub':
        'तुमच्या भागातील बातम्या आधी येतील आणि ॲप तुमच्या भाषेत बदलेल.',
    'use_location': 'माझे लोकेशन वापरा',
    'choose_state': 'तुमचे राज्य किंवा शहर निवडा',
    'location_failed': 'तुमचे लोकेशन मिळाले नाही. खाली तुमचे राज्य निवडा.',
    'location_private': 'तुमचे लोकेशन याच फोनमध्ये राहते.',
    'language': 'भाषा',
    'next': 'पुढे',
    'topics': 'विषय',
    'topics_title': 'तुम्हाला काय वाचायचे आहे?',
    'topics_sub': 'किमान एक निवडा. हे तुमच्या फीडमध्ये आधी येतील.',
    'start_reading': 'वाचायला सुरुवात करा',
    'search_place': 'राज्य किंवा शहर शोधा',
    'all_india': 'संपूर्ण भारत',
    'cat_jobs': 'नोकऱ्या',
    'job_role': 'पद',
    'vacancies': 'रिक्त जागा',
    'eligibility': 'पात्रता',
    'start_date': 'सुरुवातीची तारीख',
    'last_date': 'शेवटची तारीख',
    'fee': 'शुल्क',
    'see_notice': 'अधिकृत सूचना पहा',
    'apply_now': 'अर्ज करा',
    'official_site': 'अधिकृत वेबसाइट',
    'job_warning':
        'अर्ज करण्यापूर्वी किंवा शुल्क भरण्यापूर्वी अधिकृत सूचना पहा.',
    'follow': 'फॉलो करा',
    'notifications': 'सूचना',
    'mark_all_read': 'सर्व वाचले म्हणून खूण करा',
    'all_caught_up': 'नवीन सूचना नाहीत',
    'headline_hint': 'मथळा',
    'story_hint': 'काय घडले? कोण, कुठे आणि कधी?',
    'add_photo': 'फोटो जोडा',
    'take_photo': 'फोटो काढा',
    'choose_photo': 'गॅलरीतून निवडा',
    'add_location': 'ठिकाण जोडा',
    'post_note':
        'प्रत्येक पोस्ट तपासल्यानंतरच “User Submitted” म्हणून फीडमध्ये दिसते.',
    'post_done': 'पाठवले. मंजुरीनंतर फीडमध्ये दिसेल.',
    'post_failed': 'आत्ता पोस्ट झाली नाही. थोड्या वेळाने प्रयत्न करा; तुमचा मजकूर इथेच आहे.',
    'photo_failed':
        'फोटो अपलोड झाला नाही. पुन्हा प्रयत्न करा किंवा तो काढून पोस्ट करा.',
    'headline_empty': 'मथळा लिहा.',
    'headline_long': 'मथळा 10 शब्दांपर्यंत ठेवा.',
    'story_short': 'किमान 20 शब्द लिहा. सुमारे 60 उत्तम.',
    'post_limit': 'आजची 10 पोस्टची मर्यादा संपली. उद्या प्रयत्न करा.',
    'signin_post': 'बातमी पोस्ट करण्यासाठी साइन इन करा',
    'signin_chat': 'चॅट करण्यासाठी साइन इन करा',
    'signin_chat_sub': 'इतर वाचकांना तुमचे संदेश दिसत नाहीत.',
    'search_people': 'नाव किंवा @username शोधा',
    'no_chats': 'अजून चॅट नाहीत. मित्राचे नाव किंवा @username शोधा.',
    'suggested_people': 'सुचवलेले लोक',
    'suggested_reporters': 'फॉलो करण्यासाठी रिपोर्टर',
    'sign_up': 'साइन अप',
    'log_in': 'लॉग इन',
    'sign_up_or_log_in': 'साइन अप किंवा लॉग इन',
    'create_account': 'खाते तयार करा',
    'your_name': 'तुमचे नाव',
    'password': 'पासवर्ड',
    'have_account': 'खाते आहे? लॉग इन करा',
    'new_here': 'नवीन आहात? खाते तयार करा',
    'or': 'किंवा',
    'password_note': 'आम्ही ईमेल किंवा फोन नंबर विचारत नाही, त्यामुळे विसरलेला पासवर्ड परत मिळत नाही. तो जपून ठेवा.',
    'password_short': 'किमान 8 अक्षरे वापरा.',
    'password_same': 'पासवर्ड आणि यूजरनेम वेगळे असावेत.',
    'username_bad':
        '3 ते 20 इंग्रजी अक्षरे किंवा अंक वापरा; सुरुवात अक्षराने करा.',
    'username_refused': 'हे यूजरनेम चालणार नाही. दुसरे निवडा.',
    'wrong_login': 'यूजरनेम किंवा पासवर्ड चुकीचा आहे.',
    'try_later': 'आत्ता जमले नाही. थोड्या वेळाने प्रयत्न करा.',
    'start_title': 'तुमच्या शहराच्या बातम्या, तुमच्या भाषेत',
    'start_sub': 'क्रिकेट, नोकऱ्या, सिनेमा, बाजार आणि बरेच काही, 60 शब्दांत.',
    'username_label': 'यूजरनेम',
    'username_taken': 'हे यूजरनेम आधीच घेतले आहे',
    'privacy': 'गोपनीयता',
    'profile_picture': 'प्रोफाइल फोटो',
    'own_photo': 'फोटो निवडा',
    'photo_needs_account': 'स्वतःचा फोटो लावण्यासाठी लॉग इन करा.',
    'picture_failed': 'फोटो सेव्ह झाला नाही. पुन्हा प्रयत्न करा.',
    'report_post': 'या पोस्टची तक्रार करा',
    'report_comment': 'या टिप्पणीची तक्रार करा',
    'report_false': 'खोटी किंवा दिशाभूल करणारी माहिती',
    'report_photo': 'चुकीचा फोटो',
    'report_abuse': 'द्वेष किंवा शिवीगाळ',
    'report_adult': 'हिंसक किंवा अश्लील',
    'report_spam': 'स्पॅम किंवा जाहिरात',
    'report_copyright': 'परवानगीशिवाय कॉपी केलेले',
    'report_other': 'दुसरे कारण',
    'report_details': 'काय चुकीचे आहे?',
    'report_send': 'तक्रार पाठवा',
    'report_thanks':
        'धन्यवाद. आम्ही तपासू, आणि हे तुम्हाला पुन्हा दिसणार नाही.',
    'edit_comment': 'टिप्पणी बदला',
    'delete_comment': 'टिप्पणी हटवा',
    'delete_post': 'ही पोस्ट हटवायची?',
    'delete_post_note': 'ती टिप्पण्यांसह सर्वांसाठी हटवली जाईल.',
    'post_deleted': 'तुमची पोस्ट हटवली.',
    'edited': 'बदलले',
    'delete': 'हटवा',
    'cancel': 'रद्द करा',
    'save': 'सेव्ह करा',
    'ok': 'ठीक आहे',
    'share': 'शेअर करा',
  },
  'bn': {
    'read_source': 'পুরো খবর',
    'save_action': 'সেভ',
    'nav_news': 'খবর',
    'nav_chats': 'চ্যাট',
    'nav_post': 'পোস্ট',
    'nav_saved': 'সংরক্ষিত',
    'nav_me': 'আমি',
    'search_news': 'খবর খুঁজুন',
    'search_topics_sub': 'বিষয়, মানুষ, জায়গা',
    'search_label': 'খুঁজুন',
    'search_hint': 'বিষয়, কীওয়ার্ড বা @হ্যান্ডল',
    'search_empty_hint': 'বিষয়, কীওয়ার্ড, জায়গা বা @হ্যান্ডল দিয়ে খুঁজুন।',
    'nothing_found': '"{q}" এর জন্য কিছু পাওয়া যায়নি',
    'categories': 'বিভাগ',
    'your_goal': 'আপনার লক্ষ্য',
    'goal_question': 'আপনি কী হতে চান?',
    'goal_desc': 'লক্ষ্য ঠিক করুন এবং আপনার ফিড মিলে যাওয়া খবর, অনুপ্রেরণা ও আসল যাত্রার দিকে মনোনিবেশ করবে।',
    'goal_hint': 'যেমন আমি ক্রিকেটার হতে চাই',
    'set_my_goal': 'আমার লক্ষ্য ঠিক করুন',
    'reset_algorithm': 'অ্যালগরিদম রিসেট করুন',
    'your_interests': 'আগ্রহ',
    'goal_filtered_note':
        'ফিড শুধু এই আগ্রহগুলোতেই সীমাবদ্ধ — অন্য কোনো বিভ্রান্তি নেই।',
    'goal_set_msg': 'লক্ষ্য ঠিক হয়েছে — ফিড আপনার আগ্রহ অনুযায়ী ফিল্টার হয়েছে। পরিষ্কার করতে যেকোনো সময় রিসেট ব্যবহার করুন।',
    'no_match_msg': '"{prompt}" এর সঙ্গে মেলা কোনো খবর এখনো নেই — সর্বশেষ খবর দেখানো হচ্ছে। মেলা খবর প্রকাশ হলে এখানে দেখা যাবে।',
    'algorithm_reset_msg': 'অ্যালগরিদম রিসেট — স্বাভাবিক ফিডে ফিরে যান।',
    'empty_title': 'এখানে এখনো কিছু নেই',
    'following_empty': 'ফলোয়িংয়ে, আপনি যাদের ফলো করেন তাদের কার্ড এবং আপনার সংরক্ষিত কার্ড দেখা যায়। প্রোফাইল দেখতে ও ফলো করতে লেখককে ট্যাপ করুন।',
    'browse_all': 'সব খবর দেখুন',
    'clear_goal_browse': 'লক্ষ্য পরিষ্কার করে সব দেখুন',
    'cat_all': 'সব খবর',
    'cat_local': 'স্থানীয় খবর',
    'cat_stock': 'শেয়ার বাজার',
    'cat_sports': 'খেলাধুলা',
    'cat_movies': 'সিনেমা',
    'cat_tech': 'প্রযুক্তি',
    'cat_following': 'ফলোয়িং',
    'profile_title': 'প্রোফাইল',
    'citizen_reporter': 'নাগরিক সাংবাদিক',
    'continue_google': 'Google দিয়ে এগিয়ে যান',
    'signed_in_google': 'Google দিয়ে সাইন ইন হয়েছে',
    'sign_out': 'সাইন আউট',
    'account': 'অ্যাকাউন্ট',
    'install_title': 'InstaNews অ্যাপ ইনস্টল করুন',
    'install_sub':
        'পূর্ণ-স্ক্রিন অভিজ্ঞতার জন্য InstaNews আপনার হোম স্ক্রিনে যোগ করুন।',
    'install_sub_alt': 'Chrome/Edge-এ instanews.live খুলুন, তারপর ব্রাউজারের ইনস্টল বিকল্প ব্যবহার করুন।',
    'installed_title': 'InstaNews ইনস্টল হয়েছে',
    'installed_sub':
        'আপনি ইনস্টল করা অ্যাপ ব্যবহার করছেন। ব্রাউজার বার নেই — শুধু খবর।',
    'install_app': 'অ্যাপ ইনস্টল করুন',
    'installed': 'ইনস্টল হয়েছে',
    'invite_friends': 'বন্ধুদের আমন্ত্রণ জানান',
    'invite_sub': 'আপনার বন্ধুদের সঙ্গে InstaNews শেয়ার করুন।',
    'copy_invite_link': 'আমন্ত্রণ লিংক কপি করুন',
    'invite_link_copied': 'আমন্ত্রণ লিংক কপি হয়েছে',
    'liked': 'পছন্দ করা',
    'saved': 'সংরক্ষিত',
    'commented': 'মন্তব্য করা',
    'followers': 'অনুসারী',
    'posts': 'পোস্ট',
    'my_posts': 'আমার পোস্ট',
    'no_posts_yet': 'এখনো কোনো পোস্ট নেই — পোস্ট ট্যাব ট্যাপ করে আপনার প্রথম খবর প্রকাশ করুন।',
    'views': 'ভিউ',
    'likes': 'লাইক',
    'comments': 'মন্তব্য',
    'shares': 'শেয়ার',
    'recently_viewed': 'সম্প্রতি দেখা',
    'nothing_viewed': 'এখনো কিছু দেখা হয়নি — ফিড সোয়াইপ করুন।',
    'your_activity': 'আপনার কার্যকলাপ',
    'activity_sub': 'এই সেশনে আপনার ভিউ ও শেয়ার।',
    'viewed': 'দেখা',
    'shared': 'শেয়ার করা',
    'messages_title': 'বার্তা',
    'tagline': 'ছোট খবর, সেকেন্ডে সোয়াইপ করুন',
    'photo_prefix': 'ছবি',
    'goal_suffix': 'লক্ষ্য',
    'welcome_title': 'InstaNews-এ স্বাগতম',
    'post_news_title': 'খবর পোস্ট করুন',
    'continue_guest': 'অতিথি হিসেবে চালিয়ে যান',
    'where_title': 'আপনি কোথায় থাকেন?',
    'where_sub': 'আপনার এলাকার খবর আগে আসবে, আর অ্যাপ আপনার ভাষায় বদলে যাবে।',
    'use_location': 'আমার লোকেশন ব্যবহার করুন',
    'choose_state': 'আপনার রাজ্য বা শহর বেছে নিন',
    'location_failed': 'আপনার লোকেশন পাওয়া যায়নি। নিচে আপনার রাজ্য বেছে নিন।',
    'location_private': 'আপনার লোকেশন এই ফোনেই থাকে।',
    'language': 'ভাষা',
    'next': 'পরবর্তী',
    'topics': 'বিষয়',
    'topics_title': 'আপনি কী পড়তে চান?',
    'topics_sub': 'অন্তত একটি বেছে নিন। এগুলো আপনার ফিডে আগে আসবে।',
    'start_reading': 'পড়া শুরু করুন',
    'search_place': 'রাজ্য বা শহর খুঁজুন',
    'all_india': 'সারা ভারত',
    'cat_jobs': 'চাকরি',
    'job_role': 'পদ',
    'vacancies': 'শূন্যপদ',
    'eligibility': 'যোগ্যতা',
    'start_date': 'শুরুর তারিখ',
    'last_date': 'শেষ তারিখ',
    'fee': 'ফি',
    'see_notice': 'সরকারি বিজ্ঞপ্তি দেখুন',
    'apply_now': 'আবেদন করুন',
    'official_site': 'অফিসিয়াল ওয়েবসাইট',
    'job_warning': 'আবেদন করার বা ফি দেওয়ার আগে সরকারি বিজ্ঞপ্তি দেখে নিন।',
    'follow': 'ফলো',
    'notifications': 'বিজ্ঞপ্তি',
    'mark_all_read': 'সব পঠিত করুন',
    'all_caught_up': 'নতুন কোনো বিজ্ঞপ্তি নেই',
    'headline_hint': 'শিরোনাম',
    'story_hint': 'কী ঘটেছে? কে, কোথায়, কখন?',
    'add_photo': 'ছবি যোগ করুন',
    'take_photo': 'ছবি তুলুন',
    'choose_photo': 'গ্যালারি থেকে বেছে নিন',
    'add_location': 'জায়গা যোগ করুন',
    'post_note':
        'প্রতিটি পোস্ট যাচাইয়ের পরেই “User Submitted” হিসেবে ফিডে দেখা যায়।',
    'post_done': 'পাঠানো হয়েছে। অনুমোদনের পরে ফিডে দেখা যাবে।',
    'post_failed':
        'এখন পোস্ট করা যায়নি। একটু পরে চেষ্টা করুন; আপনার লেখা এখানেই আছে।',
    'photo_failed':
        'ছবি আপলোড হয়নি। আবার চেষ্টা করুন, অথবা ছবি সরিয়ে পোস্ট করুন।',
    'headline_empty': 'শিরোনাম লিখুন।',
    'headline_long': 'শিরোনাম ১০ শব্দের মধ্যে রাখুন।',
    'story_short': 'অন্তত ২০টি শব্দ লিখুন। প্রায় ৬০টি সবচেয়ে ভালো।',
    'post_limit': 'আজকের ১০টি পোস্টের সীমা শেষ। কাল চেষ্টা করুন।',
    'signin_post': 'খবর পোস্ট করতে সাইন ইন করুন',
    'signin_chat': 'চ্যাট করতে সাইন ইন করুন',
    'signin_chat_sub': 'অন্য পাঠকেরা আপনার বার্তা দেখতে পান না।',
    'search_people': 'নাম বা @username খুঁজুন',
    'no_chats': 'এখনো কোনো চ্যাট নেই। বন্ধুর নাম বা @username খুঁজুন।',
    'suggested_people': 'প্রস্তাবিত মানুষ',
    'suggested_reporters': 'ফলো করার মতো রিপোর্টার',
    'sign_up': 'সাইন আপ',
    'log_in': 'লগ ইন',
    'sign_up_or_log_in': 'সাইন আপ বা লগ ইন',
    'create_account': 'অ্যাকাউন্ট খুলুন',
    'your_name': 'আপনার নাম',
    'password': 'পাসওয়ার্ড',
    'have_account': 'অ্যাকাউন্ট আছে? লগ ইন করুন',
    'new_here': 'নতুন? অ্যাকাউন্ট খুলুন',
    'or': 'অথবা',
    'password_note': 'আমরা ইমেল বা ফোন নম্বর চাই না, তাই ভুলে যাওয়া পাসওয়ার্ড ফেরত পাওয়া যায় না। যত্নে রাখুন।',
    'password_short': 'অন্তত ৮টি অক্ষর ব্যবহার করুন।',
    'password_same': 'পাসওয়ার্ড আর ইউজারনেম আলাদা হতে হবে।',
    'username_bad': '৩ থেকে ২০টি ইংরেজি অক্ষর বা সংখ্যা; শুরু অক্ষর দিয়ে।',
    'username_refused': 'এই ইউজারনেম ব্যবহার করা যাবে না। অন্যটি বেছে নিন।',
    'wrong_login': 'ইউজারনেম বা পাসওয়ার্ড ভুল।',
    'try_later': 'এখন করা গেল না। একটু পরে চেষ্টা করুন।',
    'start_title': 'আপনার শহরের খবর, আপনার ভাষায়',
    'start_sub': 'ক্রিকেট, চাকরি, সিনেমা, বাজার ও আরও অনেক কিছু, ৬০ শব্দে।',
    'username_label': 'ইউজারনেম',
    'username_taken': 'এই ইউজারনেম আগেই নেওয়া হয়েছে',
    'privacy': 'গোপনীয়তা',
    'profile_picture': 'প্রোফাইল ছবি',
    'own_photo': 'ছবি বাছুন',
    'photo_needs_account': 'নিজের ছবি দিতে লগ ইন করুন।',
    'picture_failed': 'ছবি সেভ করা যায়নি। আবার চেষ্টা করুন।',
    'report_post': 'এই পোস্ট রিপোর্ট করুন',
    'report_comment': 'এই মন্তব্য রিপোর্ট করুন',
    'report_false': 'মিথ্যা বা বিভ্রান্তিকর',
    'report_photo': 'ভুল ছবি',
    'report_abuse': 'ঘৃণা বা গালিগালাজ',
    'report_adult': 'সহিংস বা অশ্লীল',
    'report_spam': 'স্প্যাম বা বিজ্ঞাপন',
    'report_copyright': 'অনুমতি ছাড়া কপি করা',
    'report_other': 'অন্য কারণ',
    'report_details': 'কী ভুল আছে?',
    'report_send': 'রিপোর্ট পাঠান',
    'report_thanks': 'ধন্যবাদ। আমরা দেখব, এটি আপনাকে আর দেখানো হবে না।',
    'edit_comment': 'মন্তব্য বদলান',
    'delete_comment': 'মন্তব্য মুছুন',
    'delete_post': 'এই পোস্ট মুছবেন?',
    'delete_post_note': 'মন্তব্যসহ এটি সবার জন্য মুছে যাবে।',
    'post_deleted': 'আপনার পোস্ট মুছে ফেলা হয়েছে।',
    'edited': 'বদলানো হয়েছে',
    'delete': 'মুছুন',
    'cancel': 'বাতিল',
    'save': 'সেভ করুন',
    'ok': 'ঠিক আছে',
    'share': 'শেয়ার করুন',
  },
};

/// Localized UI strings for [language] (picker display name, e.g.
/// 'తెలుగు'). Missing keys fall back to English.
class AppStrings {
  const AppStrings(this.language);

  final String language;

  String get code => languageCodeForDisplay(language);

  String t(String key) => _localized[code]?[key] ?? _en[key] ?? key;

  String get navNews => t('nav_news');
  String get navChats => t('nav_chats');
  String get navPost => t('nav_post');
  String get navSaved => t('nav_saved');
  String get readSource => t('read_source');
  String get saveAction => t('save_action');
  String get navMe => t('nav_me');
  String get searchNews => t('search_news');
  String get searchTopicsSub => t('search_topics_sub');
  String get searchLabel => t('search_label');
  String get searchHint => t('search_hint');
  String get searchEmptyHint => t('search_empty_hint');
  String nothingFoundFor(String query) =>
      t('nothing_found').replaceAll('{q}', query);
  String get categories => t('categories');
  String get yourGoal => t('your_goal');
  String get goalQuestion => t('goal_question');
  String get goalDesc => t('goal_desc');
  String get goalHint => t('goal_hint');
  String get setMyGoal => t('set_my_goal');
  String get resetAlgorithm => t('reset_algorithm');
  String get yourInterests => t('your_interests');
  String get goalFilteredNote => t('goal_filtered_note');
  String get goalSetMessage => t('goal_set_msg');
  String noMatchMessage(String prompt) =>
      t('no_match_msg').replaceAll('{prompt}', prompt);
  String get algorithmResetMessage => t('algorithm_reset_msg');
  String get emptyTitle => t('empty_title');
  String get followingEmpty => t('following_empty');
  String get browseAll => t('browse_all');
  String get clearGoalBrowse => t('clear_goal_browse');
  String get profileTitle => t('profile_title');
  String get citizenReporter => t('citizen_reporter');
  String get continueGoogle => t('continue_google');
  String get signedInGoogle => t('signed_in_google');
  String get signOut => t('sign_out');
  String get account => t('account');
  String get installTitle => t('install_title');
  String get installSub => t('install_sub');
  String get installSubAlt => t('install_sub_alt');
  String get installedTitle => t('installed_title');
  String get installedSub => t('installed_sub');
  String get installApp => t('install_app');
  String get installed => t('installed');
  String get inviteFriends => t('invite_friends');
  String get inviteSub => t('invite_sub');
  String get copyInviteLink => t('copy_invite_link');
  String get inviteLinkCopied => t('invite_link_copied');
  String get whatsapp => t('whatsapp');
  String get liked => t('liked');
  String get saved => t('saved');
  String get commented => t('commented');
  String get followers => t('followers');
  String get posts => t('posts');
  String get myPosts => t('my_posts');
  String get noPostsYet => t('no_posts_yet');
  String get views => t('views');
  String get likes => t('likes');
  String get comments => t('comments');
  String get shares => t('shares');
  String get recentlyViewed => t('recently_viewed');
  String get nothingViewed => t('nothing_viewed');
  String get yourActivity => t('your_activity');
  String get activitySub => t('activity_sub');
  String get viewed => t('viewed');
  String get shared => t('shared');
  String get messagesTitle => t('messages_title');
  String get tagline => t('tagline');
  String get photoPrefix => t('photo_prefix');
  String get goalSuffix => t('goal_suffix');
  String get welcomeTitle => t('welcome_title');
  String get postNewsTitle => t('post_news_title');
  String get editUsername => t('edit_username');
  String get usernameLabel => t('username_label');
  String get usernameRulesHint => t('username_rules_hint');
  String get usernameTaken => t('username_taken');
  String get usernameVulgar => t('username_vulgar');
  String get usernameInvalid => t('username_invalid');
  String usernameCooldown(Duration remaining) {
    final text = remaining.inHours >= 1
        ? '${remaining.inHours}h'
        : '${remaining.inMinutes}m';
    return t('username_cooldown').replaceAll('{time}', text);
  }

  String usernameUpdated(String handle) =>
      t('username_updated').replaceAll('{handle}', handle);
  String get signInToEditUsername => t('sign_in_to_edit');
  String get usernameSave => t('username_save');
  String get usernameCancel => t('username_cancel');

  String categoryLabel(NewsCategory category) => t('cat_${category.name}');
}

/// Parses a Google-gtx translate response body into plain text.
String parseGoogleTranslateBody(String body) {
  final decoded = jsonDecode(body) as List;
  final segments = decoded[0] as List;
  return segments.map((segment) => (segment as List)[0].toString()).join();
}

/// Parses a MyMemory response body into plain text.
String parseMyMemoryBody(String body) {
  final decoded = jsonDecode(body) as Map<String, dynamic>;
  final data = decoded['responseData'] as Map<String, dynamic>?;
  return (data?['translatedText'] ?? '').toString();
}

/// The language Google recognised in a response body, such as `te`.
String? parseGoogleSourceLanguage(String body) {
  final decoded = jsonDecode(body);
  return decoded is List && decoded.length > 2 ? decoded[2] as String? : null;
}

/// Parses a Google Input Tools body: text typed in Latin letters, in the
/// letters of its own language. Null when it gives none.
String? parseInputToolsBody(String body) {
  final decoded = jsonDecode(body);
  if (decoded is! List || decoded.length < 2 || decoded[0] != 'SUCCESS') {
    return null;
  }
  return [
    for (final part in decoded[1] as List)
      ((part as List)[1] as List).isEmpty ? part[0] : (part[1] as List).first,
  ].join().replaceAllMapped(
    // Numbers stay as people read them: 20, not in the script's own digits.
    RegExp(
      '[\u0966-\u096F\u09E6-\u09EF\u0BE6-\u0BEF\u0C66-\u0C6F\u0CE6-\u0CEF\u0D66-\u0D6F]',
    ),
    (digit) => '${(digit[0]!.codeUnitAt(0) - 6) % 16}',
  );
}

/// Language of [text] by its letters, or null for Latin ones. Hindi stands
/// for Marathi too: both use the same letters.
String? scriptLanguage(String text) {
  for (final rune in text.runes) {
    if (rune >= 0x0900 && rune <= 0x097F) return 'hi';
    if (rune >= 0x0980 && rune <= 0x09FF) return 'bn';
    if (rune >= 0x0B80 && rune <= 0x0BFF) return 'ta';
    if (rune >= 0x0C00 && rune <= 0x0C7F) return 'te';
    if (rune >= 0x0C80 && rune <= 0x0CFF) return 'kn';
    if (rune >= 0x0D00 && rune <= 0x0D7F) return 'ml';
  }
  return null;
}

/// Runtime MT for news text with an in-memory cache. Google gtx is
/// tried first, MyMemory as fallback; any failure returns the source.
class TranslationService {
  TranslationService._();

  static final Map<String, String> _cache = {};
  static final Map<String, Future<String>> _inFlight = {};

  static const String _prefTranslations = 'pulseswipe_translations';
  static const int _keep = 240;
  static Timer? _saveTimer;

  static String _key(String code, String text) => '$code|$text';

  /// Texts that readers wrote, in any language and also in Latin letters
  /// ("Maa oorilo"). Everything else comes from the newsroom, in English.
  static final Set<String> _byReaders = {};

  static void markWrittenByReader(Iterable<String> texts) {
    for (final text in texts) {
      if (!_byReaders.add(text)) continue;
      // Shown as written until the translation is there.
      final script = scriptLanguage(text);
      if (script != null) unawaited(loadLanguageFonts(script));
    }
  }

  /// Whether [text] has to be translated for a reader of language [code].
  static bool needed(String code, String text) =>
      code != 'en' || _byReaders.contains(text);

  /// Restores recent translations so the first story opens translated.
  static Future<void> restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefTranslations);
      if (saved == null) return;
      (jsonDecode(saved) as Map<String, dynamic>).forEach((key, value) {
        _cache.putIfAbsent(key, () => value as String);
      });
    } catch (e) {
      debugPrint('Saved translations unavailable: $e');
    }
  }

  static void _remember(String key, String translated) {
    _cache[key] = translated;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(seconds: 2), () async {
      try {
        final recent = _cache.entries.skip(math.max(0, _cache.length - _keep));
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(
          _prefTranslations,
          jsonEncode(Map.fromEntries(recent)),
        );
      } catch (_) {}
    });
  }

  /// Keeps a translation that the server made.
  static void keep(String code, String text, String translated) {
    if (translated.trim().isNotEmpty) _cache[_key(code, text)] = translated;
  }

  /// While the server's translations are on their way nothing is asked of
  /// the free services, which refuse a phone that asks too often.
  static Future<void>? _stored;

  static void waitFor(Future<void> stored) {
    final wait = stored
        .catchError((Object _) {})
        .timeout(const Duration(seconds: 5), onTimeout: () {});
    _stored = wait;
    unawaited(
      wait.whenComplete(() {
        if (identical(_stored, wait)) _stored = null;
      }),
    );
  }

  /// Translates [texts] before they are shown.
  static Future<void> prepare(String displayLanguage, Iterable<String> texts) =>
      Future.wait([for (final t in texts) translateTo(displayLanguage, t)]);

  static String? cached(String code, String text) => _cache[_key(code, text)];

  static Future<String> translateTo(String displayLanguage, String text) async {
    final code = languageCodeForDisplay(displayLanguage);
    if (!needed(code, text) || text.trim().isEmpty) return text;
    final key = _key(code, text);
    if (!_cache.containsKey(key)) await _stored;
    final hit = _cache[key];
    if (hit != null) return hit;
    // The same text is often on screen more than once: ask only once.
    final fetch = _byReaders.contains(text) ? _fetchReaderText : _fetch;
    return _inFlight[key] ??= fetch(code, text, key).whenComplete(() {
      _inFlight.remove(key);
    });
  }

  static Future<String> _google(String from, String to, String text) async {
    final resp = await http
        .get(
          Uri.parse(
            'https://translate.googleapis.com/translate_a/single'
            '?client=gtx&sl=$from&tl=$to&dt=t'
            '&q=${Uri.encodeQueryComponent(text)}',
          ),
        )
        .timeout(const Duration(seconds: 10));
    if (resp.statusCode != 200) throw StateError('HTTP ${resp.statusCode}');
    return resp.body;
  }

  /// From whatever language the reader wrote in.
  static Future<String> _fetchReaderText(
    String code,
    String text,
    String key,
  ) async {
    try {
      final body = await _google('auto', code, text);
      final from = parseGoogleSourceLanguage(body);
      var result = parseGoogleTranslateBody(body);
      if (from != null &&
          scriptLanguage(text) == null &&
          _languageCodes.containsValue(from) &&
          from != 'en') {
        // Typed in Latin letters, which Google does not translate well: first
        // into the letters of the language.
        final resp = await http
            .get(
              Uri.parse(
                'https://inputtools.google.com/request'
                '?itc=$from-t-i0-und&num=1&ie=utf-8&oe=utf-8'
                '&text=${Uri.encodeQueryComponent(text)}',
              ),
            )
            .timeout(const Duration(seconds: 10));
        final native = resp.statusCode == 200
            ? parseInputToolsBody(utf8.decode(resp.bodyBytes))
            : null;
        if (native != null) {
          result = from == code
              ? native
              : parseGoogleTranslateBody(await _google(from, code, native));
        }
      }
      if (result.trim().isNotEmpty) {
        _remember(key, result);
        return result;
      }
    } catch (e) {
      debugPrint('Translation of a reader text failed: $e');
    }
    return text;
  }

  static Future<String> _fetch(String code, String text, String key) async {
    try {
      final uri = Uri.parse(
        'https://translate.googleapis.com/translate_a/single'
        '?client=gtx&sl=en&tl=$code&dt=t&q=${Uri.encodeQueryComponent(text)}',
      );
      final resp = await http.get(uri).timeout(const Duration(seconds: 10));
      if (resp.statusCode == 200) {
        final parsed = parseGoogleTranslateBody(resp.body);
        if (parsed.trim().isNotEmpty) {
          _remember(key, parsed);
          return parsed;
        }
      }
    } catch (_) {
      // Fall through to MyMemory.
    }

    try {
      final uri = Uri.parse(
        'https://api.mymemory.translated.net/get'
        '?q=${Uri.encodeQueryComponent(text)}&langpair=en|$code',
      );
      final resp = await http.get(uri).timeout(const Duration(seconds: 10));
      if (resp.statusCode == 200) {
        final parsed = parseMyMemoryBody(resp.body);
        if (parsed.trim().isNotEmpty &&
            !parsed.toUpperCase().contains('MYMEMORY WARNING')) {
          _remember(key, parsed);
          return parsed;
        }
      }
    } catch (_) {
      // Graceful: caller keeps showing the source text.
    }
    return text;
  }
}

/// A [Text] that shows [text] in the source language instantly, then
/// swaps in the machine translation for [language] once it arrives.
/// English (and any failure) keeps [text] unchanged.
class TranslatedText extends StatefulWidget {
  const TranslatedText(
    this.text, {
    super.key,
    required this.language,
    this.style,
    this.maxLines,
    this.overflow,
    this.textAlign,
  });

  final String text;

  /// Picker display name from AppState.language (e.g. 'తెలుగు').
  final String language;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;

  @override
  State<TranslatedText> createState() => _TranslatedTextState();
}

class _TranslatedTextState extends State<TranslatedText> {
  late String _shown;

  @override
  void initState() {
    super.initState();
    _shown = widget.text;
    _load();
  }

  @override
  void didUpdateWidget(covariant TranslatedText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text ||
        oldWidget.language != widget.language) {
      _shown = widget.text;
      _load();
    }
  }

  Future<void> _load() async {
    final requestedText = widget.text;
    final requestedLanguage = widget.language;
    final code = languageCodeForDisplay(requestedLanguage);
    if (!TranslationService.needed(code, requestedText)) return;
    final cached = TranslationService.cached(code, requestedText);
    if (cached != null) {
      if (mounted) setState(() => _shown = cached);
      return;
    }
    final result = await TranslationService.translateTo(
      requestedLanguage,
      requestedText,
    );
    if (!mounted) return;
    if (widget.text != requestedText || widget.language != requestedLanguage) {
      return;
    }
    if (result != requestedText) setState(() => _shown = result);
  }

  @override
  Widget build(BuildContext context) {
    // Indian scripts stack marks above and below the letters: give them
    // more air than the tight Latin headlines have.
    var style = widget.style;
    if (languageCodeForDisplay(widget.language) != 'en') {
      style = (style ?? const TextStyle()).copyWith(
        height: math.max(style?.height ?? 0, 1.5),
        letterSpacing: 0,
      );
    }
    return Text(
      _shown,
      style: style,
      maxLines: widget.maxLines,
      overflow: widget.overflow,
      textAlign: widget.textAlign,
    );
  }
}

/// Builds with [texts] in [language]: at once when their translations are
/// known (the feed prepares them ahead), otherwise in English until they
/// arrive, all together.
class TranslatedBuilder extends StatefulWidget {
  const TranslatedBuilder({
    super.key,
    required this.texts,
    required this.language,
    required this.builder,
  });

  final List<String> texts;
  final String language;
  final Widget Function(BuildContext context, List<String> texts) builder;

  @override
  State<TranslatedBuilder> createState() => _TranslatedBuilderState();
}

class _TranslatedBuilderState extends State<TranslatedBuilder> {
  @override
  void initState() {
    super.initState();
    _prepare();
  }

  @override
  void didUpdateWidget(TranslatedBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.language != widget.language ||
        !listEquals(oldWidget.texts, widget.texts)) {
      _prepare();
    }
  }

  List<String?> get _known {
    final code = languageCodeForDisplay(widget.language);
    return [
      for (final text in widget.texts)
        TranslationService.needed(code, text)
            ? TranslationService.cached(code, text)
            : text,
    ];
  }

  Future<void> _prepare() async {
    if (!_known.contains(null)) return;
    await TranslationService.prepare(widget.language, widget.texts);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final known = _known;
    return widget.builder(
      context,
      known.contains(null) ? widget.texts : known.cast<String>(),
    );
  }
}
