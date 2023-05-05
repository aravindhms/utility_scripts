from selenium import webdriver
from selenium.webdriver.common.by import By
import random
import time
import string


def generate_random_text(length):
    """Generate a random string of letters and digits of the given length."""
    letters_and_digits = string.ascii_letters + string.digits
    return ''.join(random.choice(letters_and_digits) for _ in range(length))

# Example usage: generate a random text string of length 10
# random_text = generate_random_text(10)

options = webdriver.EdgeOptions()

# Set the user agent to mimic an Android device
user_agent = "Mozilla/5.0 (Linux; Android 11; Pixel 3) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/87.0.4280.66 Mobile Safari/537.36"
options.add_argument(f'user-agent={user_agent}')

# Initialize Edge webdriver
driver = webdriver.Edge(options=options)

# Open Bing
driver.get("https://www.bing.com/")

# Perform 10 random searches
for i in range(40):
    # Generate a random search query
    search_query = generate_random_text(3)

    # Find the search box and input the query using XPath
    search_box = driver.find_element(By.XPATH, '//*[@id="sb_form_q"]')
    search_box.clear()
    search_box.send_keys(search_query)

    # Submit the search query
    search_box.submit()

    # Wait for the search results to load
    time.sleep(3)

# Close the browser window
driver.quit()


