from django.test import TestCase, override_settings


@override_settings(ALLOWED_HOSTS=["testserver"])
class HomePageTests(TestCase):
    def test_homepage_displays_welcome_message(self):
        response = self.client.get("/")

        self.assertEqual(response.status_code, 200)
        self.assertContains(response, "Django tourne dans Docker sur AWS EC2 !")
