V4CAREER STUDENT PORTAL + CHATBOT INTEGRATION
================================================

Integrated files
----------------
- static/v4career-chatbot/v4career-chatbot.css
- static/v4career-chatbot/v4career-chatbot.js
- static/v4career-chatbot/v4career-triangle-logo.svg
- static/v4career-chatbot/v4career-triangle-logo.png
- data/chatbot_knowledge_base.json
- app.py: authenticated POST /api/chat Gemini endpoint
- requirements.txt: google-genai dependency
- .env.example: Gemini environment variable names

Display behaviour
-----------------
The existing templates/base.html already loads the chatbot CSS and JavaScript only
when a user is signed in and the current endpoint is 'courses'. This is retained.
The chatbot API additionally requires an authenticated portal session.

Setup
-----
1. Install dependencies:
   pip install -r requirements.txt

2. Add these variables to the deployment environment (Render Environment) or local .env:
   GEMINI_API_KEY=your_actual_gemini_api_key
   GEMINI_MODEL=gemini-2.5-flash-lite
   GEMINI_FALLBACK_MODEL=

3. Restart the Flask app and sign in as a student.
4. Open the Courses page and use the V4Career Assistant button.
5. If the key is absent or Gemini is temporarily unavailable, the widget returns
   a user-friendly message; it does not expose the API key.

Security notes
--------------
- Do not commit .env or paste the Gemini API key into JavaScript.
- Configure a valid Gemini API key in Render's Environment settings.
- The API route requires an authenticated user.
- Add production rate limiting and CSRF protections for JSON POST endpoints before
  public launch; review Gemini quotas and billing in Google AI Studio.
- The chatbot knowledge base contains public V4Career guidance. Do not place private
  student records or confidential internal data in that JSON file.

Important
---------
The standalone chatbot Flask app was NOT copied into the portal. Its Gemini API logic
was integrated into the existing portal Flask app to avoid running a second server
or conflicting Flask routes. The chatbot's standalone .env was deliberately not copied.
