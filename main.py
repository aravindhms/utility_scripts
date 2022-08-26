import requests
# from amazon.paapi import AmazonAPI
from bs4 import BeautifulSoup
import time

def telegram_bot_sendtext(aff_url):
    headers = {'User-Agent': 'Mozilla/5.0'}
    reqs = requests.get(aff_url, headers=headers, cookies={'__hs_opt_out': 'no'})

    # using the BeaitifulSoup module
    soup = BeautifulSoup(reqs.text, 'html.parser')
    # print(soup)

    # displaying the title
    desc = soup.find("span", {"id": "productTitle"}).getText()
    mrp = soup.find("span", {"class": "a-price a-text-price a-size-base"}).getText()
    mrp=mrp[:len(mrp)//2]
    deal = soup.find("span", {"class": "a-price a-text-price a-size-medium apexPriceToPay"}).getText()
    deal = deal[:len(deal) // 2]
    # deal=soup.find("span", {"id": "priceblock_dealprice"} ).getText()
    print()

    # bot_token = '1440118682:AAGvTa4v4o-gwrl2Ud-THj3jMuKQX39Zn7I'
    # bot_chatID = '@dealsnofferschannel'
    final = desc.strip()[0:100] +'\n\n' +' ❌ ' + "MRP : " + mrp +'\n\n' +' ✅ '+"Deal Price : " + deal +'\n\n' + aff_url
    print(final)
    # send_text = 'https://api.telegram.org/bot' + bot_token + '/sendMessage?chat_id=' + bot_chatID + '&parse_mode=markdown&text=' + final

    # response = requests.get(send_text)

    # return response.json()

filepath = 'Amazon.txt'
with open(filepath,'r+') as fp:
    for line in fp:
        print(line)
        test = telegram_bot_sendtext(line)
        print(test)
    fp.truncate(0)
