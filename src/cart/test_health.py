import unittest

from app.main import health


class HealthTest(unittest.TestCase):
    def test_health_responde_up(self):
        self.assertEqual(health(), {"status": "UP"})


if __name__ == "__main__":
    unittest.main()
